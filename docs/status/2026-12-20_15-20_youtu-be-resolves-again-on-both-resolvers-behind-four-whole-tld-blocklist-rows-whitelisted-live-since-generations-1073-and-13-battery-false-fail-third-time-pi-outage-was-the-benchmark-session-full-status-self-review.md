# "All youtu.be in DNS" is answered on both resolvers: four whole-TLD blocklist rows are whitelisted and live since generation 1073 on evo-x2 and generation 13 on the Pi; the battery's paperless-gpt false FAIL came a third time; the Pi's outage of the night was the benchmark session's nix build (full status and self-review, 2026-12-20 15:20)

**Scope.** Written on 2026-12-20 between 15:20 and 15:45 CET, pinned to `3aa910bef` (`git rev-parse --short HEAD` at 15:25). It reports one session: the owner's prompt of 2026-12-19 11:59:11, `All youtu.be in DNS`, followed by "READ, UNDERSTAND, RESEARCH, REFLECT. Break this down ... Repeat until done". Every edit of the session was swept into history by the auto-commit daemon under heuristic messages; nothing was committed, pushed or forced by hand.

**Reading taken, never confirmed by the owner:** `youtu.be` was blocked for the whole household and `youtube.com` never was, so the prompt was read as "allow youtu.be in DNS" (the `baidu.com` whitelist entry in `CHANGELOG.md` is the same request shape). If it meant the opposite, the revert is four lines and two pins (section g, question 1).

**Verified here, at report time (2026-12-20 15:21 to 15:30):**

- `dig +short` from evo-x2 against `192.168.1.53`, `192.168.1.150` and `192.168.1.151`: `youtu.be` and `google.be` resolve on all three; `kinewestende.be` answers `192.168.1.200` on the first two and `192.168.1.151` on the Pi (each its own block address).
- evo-x2: `/nix/var/nix/profiles/system` resolves to the same store path as `/run/current-system` (`readlink -f`, generation 1075), the `192.168.1.53` address is `LOCAL` in `/proc/net/fib_trie`, `dnsblockd`'s `/health` body carries `"dnsBlocklistEntries":2168800` (read through python; the endpoint answers HTTP 503, see d.5), boot id `fcff6e77` unchanged since 2026-12-13.
- The Pi over `ssh root@192.168.1.151`: profile `system-13-link` equals the running system (`zrzr0hfdfrpsb3m27w6b3djvqzdaam3d`), `dnsblockd` active since 2026-12-20 01:34:21 with `NRestarts=0` and the same 2,168,800 entries, `keepalived` in BACKUP (last line 06:02:30), uptime 13 days, two failed units (`bench-run.service`, `bench-watchdog.service`), kernel log of this boot read for the night (one OOM kill at 06:02:23).
- The tree at `3aa910bef`: `platforms/common/dns-blocklists.nix` lines 256 to 260 hold `baidu.com`, `www.be`, `www.cl`, `www.gd`, `www.office`; `tests/test-dns-blocker-render.nix` pins `whitelist == 82`; my files are clean in the working tree.
- `bash scripts/check-todo-system.sh` at 22:12 on 2026-12-19, before this report's rows: exit 0, `OK: TODO queue/library structure clean`, with three standing WARNs (3611 open queue rows over the ratchet cap 3555, 132 queue/library drifts, 186 unharvested reports).

**Not verified here:**

- The minute the Pi stopped answering: my last good probe is 03:12:55, my first failed one 03:57:33; the ssh session that held the killed process began 03:46:55.
- Whether Gatus alerted during the Pi outage: its API answered 401 and `/var/lib/gatus/gatus.db` is unreadable for this user.
- Why the deploy app for the Pi ran `nixos-rebuild` and `nix` as emulated aarch64 processes (observed in `/proc`, cause not read).
- Why the battery's `ss` read came back empty at 18:57 on 2026-12-19.
- What drives the I/O storms on evo-x2 (85 to 98 % `some` PSI from 03:00 to 04:15, 65 % at 15:21).
- The render check at HEAD: it was proven in a worktree at `e8d652a84` plus the change, not re-run on a later HEAD.
- The benchmark scripts on the Pi (`/root/bench-on-pi.sh`, `/root/bench-watchdog.sh`): twelve header lines read, nothing else; another session was running them at 15:15.
- The first benchmark run's own timeline (23:00 to 01:34) on the Pi.

## Self-review: what I forgot, what I would do differently

1. **The first fix was a no-op and read as done.** At 13:13 the commit `6dba3b962` added `youtu.be` to the whitelist. The whitelist of this module has no runtime key: it filters list rows at build time, so an entry helps only when a list row sits under it, and none does. The runbook's first step (read the daemon's decision log) was skipped and run later; it named `source=HaGeZi-ultimate`, and that is what led to the real row. Now written into `AGENTS.md` and the dnsblockd runbook so the next session reads the log first.
2. **I minted a duplicate TODO row.** At 22:07 I inserted a "paperless-gpt false FAIL" row into the queue and the pipeline library; the gate's output then showed two open rows for this class since 2026-10-10 and 2026-10-25. I had run the "is there a row" grep and the insert in one command instead of gating the insert on the grep. Removed again at 22:10 and the day's evidence added to the two existing rows. Rule that was already written ("check for an existing row before minting") and not followed.
3. **Three false readings of my own making, each caught before it reached a verdict:** an anchor comparison with a one-level `readlink` (`profile != current`, wrong: `readlink -f` says anchored), a `hostname -I` that the tool shell does not support (printed as a zero), and a four-character slice compared against a three-character string in a helper script (the script refused to write, so nothing was damaged).
4. **The session took about seventeen hours of wall-clock for a four-line fix.** The first hours ran five to six minutes per tool call (provider saturation), but I also spent four rounds on the other session's Pi deploy and its outage. Right to verify the failover peer; a time-boxed first look, then one watcher with a re-arm plan, would have been enough.
5. **I did not fix the battery check I had just proven wrong twice** (2026-10-10, 2026-10-25, 2026-12-19). I added evidence and left the fix to the open rows. The rewrite is about thirty lines in a script every deploy runs; with the harness and the storm downgrade it is an hour of careful work that belongs to one owner.
6. **Left for the owner that I could have decided with one more read:** whether `.local` should stay blocked whole. It is a whitelist decision with a household consequence (section g, question 2), so asking is right; I should have asked at 19:00, not at 03:00.

## a) FULLY DONE

1. **Root cause, from source and from the live daemon.** dnsblockd normalizes every accepted list row with `validation.NewDomainName(...).Normalized()` (`internal/validation/domain.go:78` at the deployed rev `ab8e8b7`: one leading `www.` and a trailing dot are stripped) and its matcher walks up the labels (`internal/dns/domaintree.go:486`). The row `www.be` (HaGeZi-ultimate, line 285680 of the live config's list) was therefore stored as `be` and matched every name under `.be`; `www.cl`, `www.gd` and `www.office` (HaGeZi-tif) did the same for three more TLDs. `youtu.be` is on no list: the decision log read `domain blocked domain=youtu.be source=HaGeZi-ultimate` at 10:59:01. Evidence: the offline enumeration over the live config (7 rows whose normalized form is one label: `www.be`, `www.cl`, `www.gd`, `www.office`, `local`, `www.sex`, `www.xxx`) and `dig` answers of `192.168.1.200` for `be`, `google.be`, `dropbox.be`, `google.cl`, `foo.gd`, `bar.office`, `x.xxx`, `x.local`.
2. **The fix in tree (`364f75393`, 2026-12-19 16:54).** `www.be`, `www.cl`, `www.gd` and `www.office` are in the permanent whitelist of `platforms/common/dns-blocklists.nix` (78 to 82 entries); the no-op entry `youtu.be` is gone; `tests/test-dns-blocker-render.nix` pins 82 for evo-x2 and for the Pi's parity. `www.sex`, `www.xxx` and `local` are left as they are (an adult TLD blocked whole is what that list is for; `local` is the owner's call).
3. **Offline proof** (detached worktree at `e8d652a84` plus the change, `~/.cache/youtu-dns/prove-lists.sh`): rows scanned 2,379,533 to 2,379,529; mapping keys 2,168,804 to 2,168,800; keys under `.be` 1,546 to 1,545, `.cl` 1,185 to 1,184, `.gd` 117 to 116, `.office` 1 to 0; `.sex` (220) and `.xxx` (1,212) unchanged; `youtu.be` 0 before and after; single-label rows 7 to 3. The render check's ten failures (gateway and decrypt pins) are identical at the parent commit of `6dba3b962`, a control; the whitelist pin passes.
4. **Deployed to evo-x2 and anchored.** Generation 1073 switched at 18:51 on 2026-12-19 (log `/var/log/systemnix-deploys/2026-12-19_18-36-23.log`): built from a detached worktree at `e8d652a84`, the commit generation 1072 was built from, plus this change. nh's activation ended with status 4 on the failing `inboxclean-sync.service` and wrote no profile generation; deploy.sh repaired the profile (`✓ anchor repaired`) and the boot entry (`✓ Boot-entry anchored`). Read by hand at 21:21: the preferred entry `nixos-3063a4fc…` carries `init=` of the running store path on `/boot` and on `/boot-mirror`, and both `loader.conf` files name it.
5. **Proven live on evo-x2, both ways.** `youtu.be` resolved at 19:20, 22:15, 02:52 and 15:21; `www.be` resolves (`84.22.115.32`); the four apex names answer empty, not the block address; six rows the lists really carry (`kinewestende.be`, `kipenmeer.be`, `geoverde.cl`, `gestionpyme.cl`, `line.gd`, `lnk.gd`) still answer `192.168.1.200` (22:15); `x.sex`, `x.xxx`, `x.local`, `reddit.com` unchanged.
6. **Deployed to the Pi and proven there.** The Pi's deploy (another session's, from the main tree, log `~/.cache/rpi3/deploy-20261219-211951.log`) switched generation 13 at 01:34:21 on 2026-12-20 with exit code 0 after 4 h 15 min. My reads at 02:54: `youtu.be` to `142.250.109.93`, the three sampled list rows to the Pi's block address, 2,168,800 entries, zero failed units. Re-read at 15:21 with the same result.
7. **Records, all in HEAD:** the `CHANGELOG.md` entry (live on both hosts, how deployed, the exit 3 breakdown); the runbook paragraph "A `www.<label>` row blocks the whole TLD" (`docs/services/dnsblockd.md:238`); the rule in `AGENTS.md` ("A blocklist row that normalizes to one label blocks the whole TLD, and the whitelist strips only rows that sit under it"); the upstream root-fix row in `docs/todo/upstream.md` and `TODO_LIST.md` (file and line evidence for dnsblockd).
8. **The battery's false FAIL closed as evidence.** The two open rows (`Storm-downgrade the ss-parse smoke probes`, open since 2026-10-10; `post-deploy-check: split "not listening" from "non-loopback bind"`, open since 2026-10-25) carry the third occurrence in both the library and the queue; my duplicate row is gone; the TODO gate is clean on that state.
9. **Hygiene.** My four git worktrees are removed (`git worktree list` names none); scratch is under `~/.cache/youtu-dns/`; the gate refusal at 18:24 was not forced; nothing was pushed.

## b) PARTIALLY DONE

1. **The failover peer's parity.** Works: generation 13 carries the rows and was verified twice. Open: the Pi's two failed units (`bench-run.service`, `bench-watchdog.service`, another session's benchmark, active at 15:15) and the runbook's "Verify after a deploy" list for generation 13, which I did not run in full. No blocker. Effort S once the benchmark units are cleared.
2. **The battery's `paperless-gpt` loopback check.** Works: the defect is documented with three dated occurrences. Open: the check itself (`scripts/post-deploy-check.sh:1539`, two `ss` reads, an empty read reported as an exposed listener). Blocker: none, ownership of a script every deploy runs. Effort M with a fixture leg.
3. **The Pi outage of the night.** Works: the end is established from the Pi's kernel log (OOM kill 06:02:23), the bench scripts' own header names the first run's swap storm. Open: the exact onset and the first run's timeline; no preventive change made. Effort M, and it is the benchmark session's and the Pi-stall row's work.
4. **The render check on a current HEAD.** Proven on base plus change only. Effort S (one `nix build --no-link .#checks.x86_64-linux.dns-blocker-render` from a clean worktree; the ten gateway pins fail there for a reason that predates this session).
5. **Formatting of the touched documents.** `nix fmt`/dprint were not run over my edits; the daemon commits without the hook.

## c) NOT STARTED

1. **dnsblockd root fix upstream:** keep the `www.` when one label would be left. Queued with file and line evidence; no dnsblockd session was opened, by decision (other sessions were committing there every few minutes).
2. **An eval-time guard for single-label rows.** Nothing exists that notices the next `www.<tld>` row when the lists refresh. Filed by this report (section f.1).
3. **`.local` and the adult TLDs.** Owner decisions (section g, question 2); one whitelist line each once decided.
4. **A watchdog on the Pi.** `RuntimeWatchdogUSec=0` and `watchdog0` inactive, read at 15:21; the open row has asked for it since 2026-12-06.
5. **The four-hour Pi deploy.** dnsblockd and the processed blocklist set were rebuilt for aarch64 under emulation on evo-x2; nothing was changed.
6. **An agent-readable Gatus history.** 401 on the API, no read permission on the database.
7. **`dnsblockd` `/health` 503** on evo-x2 (`/var/lib/dnsblockd/tracking.db`: permission denied): in the battery's baseline, owned by the report of 2026-12-19 11:36; untouched here.
8. **`inboxclean-sync.service` failing at every activation**, which turns every switch into exit 4 and makes deploy.sh repair the anchor: untouched here.

## d) TOTALLY FUCKED UP

1. **Four top-level domains of the household's DNS answered the block page, and only one symptom was noticed.** Severity: user-facing, every device, for as long as the lists have carried those rows (not established; the lists are refreshed at eval time). Root cause: a.1. Mitigation: live since 18:51 on evo-x2 and 01:34 on the Pi; the three remaining single-label blocks are deliberate or undecided. The same will happen again at the next refresh without f.1.
2. **The first fix (`6dba3b962`) changed nothing** and sat in the tree for three and a half hours as "the fix". Severity: trust. Caught by the decision-log step. Recorded in three places now.
3. **The DNS failover peer was gone for about two and a quarter hours** (03:47 to 06:02 on 2026-12-20) while evo-x2 was in an I/O storm of 85 to 98 %: DNS kept working only because evo-x2 stayed up. Same signature as 2026-12-06 (TCP accepted, no ssh banner, no DNS answer; this time ARP answered). Root cause, from the Pi's journal: another session ran the CPU benchmark suite on the Pi; its first run began 23:00:15 on 2026-12-19 and, by its own header, "went into a swap storm in 7zip-max" because 7-Zip sizes its benchmark by total RAM (885 MiB) and not by what is free; a root `nix` process (314,772 kB anonymous RSS, a build for that suite) ran inside ssh session 526 from 03:46:55 until the kernel killed it at 06:02:23 (`Out of memory: Killed process 513734 (nix)`); `nix-optimise.timer` and `nix-gc.timer` both last elapsed at 06:02:21. Mitigation today: none in place (no watchdog armed); the box recovered by itself at 06:02. Two failed transient units are still on it.
4. **evo-x2's I/O storms shaped the whole day.** The 18:24 deploy attempt was refused at `some avg10 = 26.97%` with the disk at 101 % busy; the 03:00 deploy by another session ran its battery inside 85 to 98 % for an hour; the auto-commit daemon wrote no commit between 02:50 and about 03:20; the memory guard tripped six times in 35 minutes around 22:10 on 2026-12-19 (trips #17503 to #17508) without freezing anything of this session's. Cause: not established by me (the stability library owns it).
5. **The post-deploy battery reports a security failure it has not seen.** `paperless-gpt - :8106 NOT loopback-only (the embedded UI has no auth — never expose)` on an empty `ss` read: 2026-10-10, 2026-10-25, 2026-12-19 (18:57, daemon bound to `127.0.0.1:8106` since 18:51:36 and answering 200 every minute). Severity: it turns a clean deploy into exit 3 and trains readers to ignore a real class of failure. Root cause of the empty read: unknown.
6. **`dnsblockd`'s own health endpoint answers 503 on evo-x2** (`persistence: sqlite writes are failing: opening /var/lib/dnsblockd/tracking.db for write: … permission denied`): the dashboard check and Health Hub fail in every battery. Not this session's; still open.
7. **`.local` answers the block address** (`x.local`, `printer.local` to `192.168.1.200`): a client that sends an mDNS-style name to unicast DNS gets the block page's address. Small, real, undecided.
8. **The Pi deploy's own probe printed a ready verdict on a failed read:** `resolver ready 12 s later (home.lan answers ;; communications error … timed out)`, blank `local answer` and `forward answer`, `block page no answer`, exit 0. The resolver was still loading; the wrapper's wording says otherwise.

## e) WHAT WE SHOULD IMPROVE

1. **Catch the class at evaluation, not at the block page.** The lists are fetched at eval time; a refresh brought `www.be`. A small check over the processed mapping (every key with no dot must be on an allowlist, today `local`, `sex`, `xxx`) fails the build the day the next such row arrives. Effort S to M. Filed as f.1.
2. **A one-command triage for a blocked name.** The steps exist in the runbook (decision log, deployed mapping, the list's rows, the normalized form) and were skipped once. A script that prints the four lines for a name removes the skip. Effort S.
3. **dnsblockd should refuse to turn a two-label row into a TLD block.** One rule in its normalizer; queued upstream with the evidence.
4. **The battery must not say "exposed" for "could not read".** Capture `ss` once, make an empty read its own retry-bounded verdict, keep the FAIL for a real wildcard bind, and let storm-time runs read STORM-SUSPECT. Two rows are open; three occurrences say the next one is a week away.
5. **The Pi needs a way out of a stall** (hardware watchdog armed, `RuntimeWatchdogSec`), and a rule for what may run on it: it is the DNS failover peer with 885 MiB of RAM and 442 MiB of zram, and this week it was a measurement machine twice. A build for a benchmark belongs on evo-x2 or a cross builder, copied over, never evaluated on the Pi.
6. **A Pi deploy should take minutes.** The processed blocklist set depends on an aarch64 `dnsblockd` binary and is rebuilt under emulation for 40 minutes or more, and dnsblockd itself was rebuilt from source under emulation. Deriving the processed set once for the build host (it is data) would let both hosts share one store path.
7. **Agents need a read-only view of Gatus history.** Tonight the only way to date an outage from a session was my own probes. The manifest bridge pattern (absent means WARN, never FAIL) fits.
8. **Deploy hygiene that worked and should stay:** the frozen worktree at the live commit plus the change; no forced gate; the anchor read with `readlink -f` after the deploy's process tree is gone. What should change: HEAD went undeployed for most of 2026-12-19 because red evals, storms and gate refusals stacked; a documented "fix-only hot deploy" path from the live commit would make the choice explicit instead of improvised.
9. **My own tooling, three rules:** gate an insert on the search that precedes it; `readlink -f` for anchors; `hostname -I` does not exist in the tool shell. And for a file other sessions edit by the minute (the `CHANGELOG.md`), an anchored replacement in one process beats the edit tool's read-then-write guard, which refused three times in ten minutes.
10. **Time-box watchers and say when a reading is no verdict.** A watcher with a 55-minute cap ended without a result at 22:30; the next one carried the answer. A cap needs a re-arm plan written down before it starts.

## f) Up to 50 things to do next (ranked; 36 found; "row" names where it is filed)

**Filed or carried by this session:**

1. `dns-blocker`: fail the evaluation when a blocklist row normalizes to one label, with an allowlist for the rows kept on purpose. Impact High, effort S to M, Quality. New row in `docs/todo/services.md` and the queue.
2. `rpi3-dns: give the Pi a way out of a stall that only a power pull ends`: now carries the second occurrence. Impact High (failover peer), effort M, Bug. Row open since 2026-12-06, `docs/todo/stability.md`.
3. dnsblockd upstream: keep the leading `www.` on a row that would normalize to one label. Impact High, effort M, Bug. Row filed 2026-12-19, `docs/todo/upstream.md`.
4. `Storm-downgrade the ss-parse smoke probes`: carries the third occurrence (2026-12-19 18:57). Impact High (every deploy), effort S, Bug. Row in `docs/todo/pipeline.md`, open since 2026-10-10.
5. `post-deploy-check: split "not listening" from "non-loopback bind"`: carries the third occurrence (2026-12-19 18:57). Impact High (every deploy), effort M, Bug. Row in `docs/todo/pipeline.md`, open since 2026-10-25.
6. Decide `.local` (question 2); if it is to resolve, add `local` to the whitelist and move the pin to 83. Impact Medium, effort S, Decision. Not filed: it is the owner's answer and named in the upstream row.
7. Run the runbook's "Verify after a deploy" list for generation 13 once the benchmark units are gone. Impact Medium, effort S, Documentation. Part of the Pi-stall row's follow-up; not filed separately.

**Already open elsewhere, with today's evidence for their owners:**

8. The Pi's benchmark: the first run's swap storm (23:00) and the on-Pi build (03:46 to 06:02); `bench-run.service` and `bench-watchdog.service` failed; `/run/bench-watchdog.pipe` left behind; `mkfifo` missing from the unit's PATH. Rows exist (services library, queue); the benchmark session was active at 15:15.
9. `nix-optimise.timer` and `nix-gc.timer` on the Pi both elapsed at 06:02:21, two seconds before the OOM kill: give them a memory cap or move them off the Pi's night. Impact Medium, effort S, Bug. Not filed by me; belongs with 8.
10. `systemd-fsck-root.service` was in the list of units the Pi's switch started at 01:34: check why a root fsck runs on the mounted SD card at a switch. Impact Medium, effort S, Bug. Not filed.
11. The Pi deploy wrapper's readiness probe: require a real answer before printing `ready`, print an honest verdict for a blank one. Impact Medium, effort S, Quality. Not filed; the wrapper's author is known to the owner (it was their deploy).
12. Why did the Pi deploy run `nixos-rebuild` and `nix` as emulated aarch64 processes from an x86_64 app (`/proc` tree read at 22:38)? Impact Medium, effort S, Bug. Not filed; cause not established.
13. The Pi deploy's duration: share the processed blocklist set between hosts (build-host derivation), cross-build dnsblockd for aarch64. Impact Medium, effort M, Quality. Rows about emulated builds exist in the pipeline and stability libraries; not filed by me.
14. `dnsblockd` `/health` 503 on `tracking.db` permissions. Impact Medium, effort S, Bug. Rows exist in four libraries; owned by the report of 2026-12-19 11:36.
15. `inboxclean-sync.service` fails at every activation (exit 4, anchor repaired by hand each time). Impact High, effort S to M, Bug. Rows exist.
16. `llama-chat router - /v1/models unreachable` under storm (18:57, 200 again at 19:08): a socket-activated bridge probed once during a storm. Impact Low, effort S, Quality. Not filed; fold into 4.
17. evo-x2's evening I/O storms (85 to 98 % for an hour around 03:00 on 2026-12-20; six guard trips in 35 minutes around 22:10 on 2026-12-19): the stability library owns it. Impact Critical for deploys, effort L, Bug.
18. The auto-commit daemon wrote nothing between 02:50 and about 03:20 under that storm. Impact Low, effort S, Quality. Not filed.
19. The gate refused the 18:24 deploy on `I/O PSI some avg10 = 26.97% WITH disk busy = 101.0%`: the open decision on the `DEPLOY_FORCE_PRESSURE` ladder is the owner's. Impact Medium, Decision. Row exists.
20. Agent access to Gatus history (API 401, database unreadable). Impact Medium, effort S, Quality. Rows exist in the monitoring library.
21. `busctl get-property … /org/freedesktop/systemd1/unit/<name>.service` answered `Invalid object path` twice in this agent shell (for `keepalived.service` and `dnsblockd.service`), where `AGENTS.md` documents it as the live-probe path: verify the recipe or the shell. Impact Low, effort S, Documentation. Not filed.
22. `hostname -I` and `xargs` in the tool shell: the first is a builtin without the flag, the second is blocked in yolo mode. Add both to the shell traps in `AGENTS.md`. Impact Low, effort S, Documentation.
23. The TODO gate took 4 minutes once and timed out at 240 seconds once under the storm, and 2 minutes when calm: fine for a hook, note it for anyone who times it. Impact Low, effort S, Quality. Not filed.
24. The ratchet: 3611 open queue rows against a cap of 3555 (WARN). This session's net contribution is one open row (the upstream one); the duplicate was removed. Impact Medium, effort M, Cleanup. Row exists ("Next prune-done-todos cycle is due").
25. 186 unharvested reports and 132 queue/library drifts (gate WARNs at 22:12). Impact Medium, effort L, Cleanup. Rows exist.

**Smaller follow-ups of this session:**

26. Re-run the render check from a clean worktree on a current HEAD and record whether the ten gateway pins still fail (they are not this change's). Impact Low, effort S, Quality.
27. A one-command blocked-name triage (`dns-why-blocked.sh <name>`): decision log, mapping key, list and row, normalized form. Impact Medium, effort S, Feature.
28. After the upstream fix is deployed: decide whether the four stopgap rows stay (defence in depth) or go, and move the pin accordingly. Impact Low, effort S, Cleanup.
29. The dnsblockd decision log is sampled after 500 messages per level, so an absent `domain blocked` line proves nothing: document it in the triage paragraph or add an unsampled lookup. Impact Medium, effort S, Documentation.
30. Blocked answers are cached for 60 seconds (`dns_block_ttl: 60`): one sentence in the runbook's "after a fix" step so nobody re-tests inside the minute. Impact Low, effort S, Documentation.
31. Scratch under `~/.cache/youtu-dns/` (helper scripts, gate logs, deploy stdout): keep until the Pi-stall row closes, then trash. Impact Low, effort S, Cleanup.
32. `docs/services/rpi3-dns.md` "Deploy outcomes so far": add generation 13 (4 h 15 min, exit 0, the probe's wording). Impact Low, effort S, Documentation. The deploying session's line to write.
33. `AGENTS.md`'s rpi3-dns row still says the LAN time server is "deploy pending": chronyd is active on the Pi since 01:34. Impact Low, effort S, Documentation. The time-server session's line to write.
34. `docs/DOMAIN_LANGUAGE.md`: one term for a list row that normalizes to one label ("whole-TLD row"), used by the runbook, the audit of f.1 and the upstream row. Impact Low, effort S, Documentation.
35. The Pi's store went from 6.2 GB to 12 GB at the deploy and back to 9.9 GB after the 06:02 GC: keep two generations there, as intended. Impact Low, effort S, Cleanup. Nothing to do unless the next deploy grows it again.
36. This report's three questions (section g). Impact High for 1 and 3, effort none, Decision.

## g) Questions I cannot answer myself

1. **Did "All youtu.be in DNS" mean "allow", and may the four list rows themselves stay reachable?** I read it as allow, from the `baidu.com` entry and because `youtube.com` was never blocked. If it meant block, or if `www.be`, `www.cl`, `www.gd`, `www.office` should stay blocked while the TLDs open, that is a different fix (a runtime override in dnsblockd's config, since the whitelist is binary per row) and the four lines come out again.
2. **Should `.local` stop answering the block address?** `local` is a StevenBlack row that blocks the whole label; `printer.local` answers `192.168.1.200`. I cannot tell whether anything in this house relies on that block or on mDNS names resolving through unicast DNS.
3. **May the Pi be used for benchmarks and builds while it is the DNS failover peer?** The benchmark suite built its tools on the Pi and sized a test by its total RAM; the result was two stalls in one night. If the Pi is a measurement machine only on request, the rule belongs in `bench/README.md`; if it is never one, the suite needs a different board.

## Harvest log

- Filed by this report: f.1 (new pair: `docs/todo/services.md` and the queue, `[ready]`).
- Evidence added by this report: f.2 (`docs/todo/stability.md` and the queue, the Pi-stall row). f.3 and f.4/5 were filed on 2026-12-19.
- Deliberately not harvested: f.6 and f.36 (owner decisions, section g); f.7 (part of the Pi-stall row's work); f.8 to f.15 and f.17 to f.20 and f.24 to f.25 (rows already exist in the services, stability, monitoring and pipeline libraries, named in each item); f.9 to f.12 and f.16 and f.18 and f.21 to f.23 (observations of other sessions' work or of the tooling, kept here as evidence for their owners, ROUTABLE by a later harvest); f.26 to f.35 (small follow-ups of this session, ROADMAP candidates for the next harvest rather than rows tonight: the queue is 56 rows over its cap).
