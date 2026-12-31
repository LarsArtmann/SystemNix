# The native browser of the television on YouTube, diagnosed in three sittings: the set is tight at rest (load 33, 344 MB swapped with nothing open) and decodes in hardware; the hook watch's 118 MB push at every run stalled the morning's playback and wrote 2 GB to the eMMC in three hours — full status a to g with self-review

**Report time:** 2026-12-31 18:57 CET · **HEAD at write:** `4499f55ba` · **Host:** evo-x2 · **Live generation:** 1105, revision `2ed5af376` (read from `/nix/var/nix/profiles/system`, 18:56)

## Scope

The owner asked why the native browser of the television performs badly on YouTube, then asked for the answer broken into steps, executed and verified one at a time, and at the end for this status with a self-review. One session, interrupted twice: its context was compacted once (15:4x), and the turn was cut once while the runbook section was being rewritten (18:4x; nothing was lost, the section went in from a prepared file at 18:50). The set is the LG 65UP75003LF (`television.home.lan`, 192.168.1.10, webOS 6.5.3).

Files changed by this session: `docs/services/lg-tv.md` (one new section, rewritten once at 18:50 when the evening readings arrived), `docs/todo/desktop.md` (one row narrowed, one row added), `TODO_LIST.md` (one row added), `CHANGELOG.md` (one entry), this report and its row in `docs/status/README.md`. Nothing was deployed and nothing was changed on the set: every read there went over the existing ssh door (`root@192.168.1.10`) and wrote nothing. The probes did start processes on the set (about 1,500 short-lived ones in the pass of 18:33, on a set with 48 MB free).

**Verified here (every figure read in this session; "CET" is the clock of evo-x2, the set's log is in UTC):**

- **The set with YouTube open, morning boot, about 13:00** (`/proc/meminfo`, `/proc/swaps`, `/proc/loadavg`, `/proc/vmstat`, `/proc/*/status` over ssh): `MemTotal` 1,363,052 kB, `MemFree` 24,892 kB, `MemAvailable` 193,364 kB, `SwapFree` 376,296 of 921,592 kB (545 MB swapped: `eswap` 521,244 kB used, `apphib` 24,052); load 36.56, 37.13, 36.44 with `4/1187` runnable; since that boot `pswpin` 419,247, `pswpout` 617,457, `pgmajfault` 358,060, `allocstall` 3,083; two processes named `chrome` (247 MB resident and 142 MB swapped; 70 MB and 21 MB).
- **The set with the browser closed, evening boot, 18:26 and 18:33** (two probe scripts, 197 and 129 lines, kept under `~/.cache/tv-browser-perf/probe1-1824.out` and `probe3.out`, not durable): uptime 10,763 s at 18:26:24, so booted at 15:27; no process named `chrome`; `MemFree` 48,148 kB, `MemAvailable` 422,772 kB, `SwapFree` 577,120 of 921,592 kB (344 MB swapped); `Slab` 121,816 kB, `CmaTotal` 200,704 kB with `CmaFree` 1,788 kB; load 33.62, 33.24, 33.29 with `2/1255` runnable; `R=2 D=32 S=1216 Z=0`, the 32 in `D` named (`vdec_task1` to `3`, `hdcp22_hdmi_rx_` ×4, `DMS_SetDS_Task` ×2, `sub_render_tsk_`, `sub_disp_flip_t`, `VDEC_EX_Task`, `TSP_ISR_Task`, `sar-polling`, `mstar_wdt_detec`, `bbd_task`, `XC_MUTE_Monitor`, `faceWindow_demo`, `gop_dbg_monitor`, `tee_ramlog_loop`, `SignalPollTask`, `Power saving th`, `wfm_resume_thre`, `mcast_bbd_calc_`), all in `MsOS_WaitEvent`, `msleep` or `kthread`.
- **Processes of the set by swap (18:33):** 1,259,708 kB of `VmRSS` plus `VmSwap` over every process: 946,396 kB resident and 313,312 kB swapped; `surface-manager` 26 MB swapped, `com.webos.app.home` 25 MB, `legacy-broadcast` 24 MB, four `WebAppMgr` 58 MB, 217 MB over 150 other services (`netflix` 4 MB swapped beside 31 MB resident, `homekit` 11 MB resident).
- **CPU of the set at rest (ticks of 5 s at 18:33, 500 per core):** `surface-manager` 183, the home app 116, `qml-runner` 98, `iconnectivity` 50, `memchute` 46, `kswapd0` 44, `admanager` 40, `cobalt` 19, `lginput2` 18, `connmand` 18, `pqcontroller` 17, `cpu_audio` 13 (the probe's own two shells: 46). The 14 named spend 671 of the 2,000 ticks.
- **The swap device:** `/proc/swaps` names `/dev/mapper/eswap` (614,396 kB, 320,884 used) and `/dev/mapper/apphib` (307,196 kB); `/sys/block/dm-0/slaves` is `mmcblk0p47`, `/sys/block/dm-1/slaves` is `mmcblk0p49`; `/proc/modules` lists `dm_eswap` and `dm_eswap_ad`. `/proc/diskstats` at 18:33: `dm-0` 525,245 reads and 733,212 writes, `mmcblk0p47` 0 and 0; 20,004 ms of read time over 525,245 reads. `/proc/sys/vm/swappiness` 100; `zram0` exists with `disksize` 0 and no I/O; `mkswap`, `swapon`, `swapoff`, `zramctl` are on the image.
- **The eMMC by partition since 15:27** (`/proc/diskstats`, 18:26): `mmcblk0` 6,747 MB read and 2,156 MB written; `mmcblk0p54` (mounted at `/mnt/lg/appstore` and `/media`, 2,148,572 kB, 64% used, read from `/proc/mounts` and `df`) 2,999 MB read and **2,050 MB written** in 16,445 writes; `mmcblk0p27` (the system image, not read from `/proc/mounts`) 3,232 MB read; `mmcblk0p49` 53 MB read. `/media/developer/systemnix-chromium.ipk` was 118,280,444 B, dated 18:32.
- **The Wi-Fi** (`iw dev wlan0 link`, 18:33): connected on 5260 MHz, signal −37 dBm, send rate 780 Mbit/s, 3,366 MB received since boot; `/sys/class/net/eth0/operstate` is `down`. `resolv.conf` of the set names `127.0.0.1` (the proxy of connman).
- **The set's own log of the morning** (`/tmp/var/log/legacy-log*.gz`, ramfs, read 18:38 to 18:41): 2,754 lines name `chrome`, all of the form of GStreamer's log of the browser (pid 5522): `gstomxvideodec`, `gstmvsink`, `gstomxaudiopassthroughdec`. 502 lines read `gst_base_sink_is_too_late:<gstmvsink> buffer is too late` (the first: 94 ms late against 5 ms), **78 in 08:59Z and 09:00Z, 12 in the half hour after, 412 from 09:33Z to 09:38Z** (61, 30, 68, 83, 122, 48 a minute). Decoder state changes run from 08:58Z to 09:38Z, none after.
- **The hook watch of the day** (`journalctl -u television-hook.service`): 10:32:06 reached the set, `DIFF browser2 version television: 1.1.38, tree: 1.1.39`, copied the package; 10:34:17 `still at 1.1.38 after 90 s`; from 10:42 to 14:52 `the television does not answer` on every run read; 18:22:21 the same `DIFF` again, 18:24:28 `still at 1.1.38 after 90 s: luna-send ended with 0`, the unit failed (`status=1/FAILURE`, `OnFailure` triggered). The install log on the set (`/tmp/systemnix-install.log`) holds that one line.
- **dnsblockd** (`journalctl -u dnsblockd --since today | grep 'domain blocked' | grep client=192.168.1.10`): 22 blocks, the last at 10:38:15, none under `googlevideo`, `youtube`, `ytimg` or `ggpht`; `dig @192.168.1.53 www.youtube.com` 46 ms uncached, 0 ms cached, asked from evo-x2.
- **What YouTube serves** (asked from evo-x2 over `openssl s_client`, with the agent of the set's browser as the access log of the dashboard records it): `/` is the desktop site, client `WEB`, 970 KB of HTML, 39 scripts, 9 bundles of 1,512,027 B in ES5; a watch page 1.54 MB of HTML and 7 bundles of 4,257,777 B; `/tv` is client `TVHTML5`, 234 KB of HTML and one bundle of 1,196,848 B, no redirect.
- **Two web searches by subagents** (received 14:5x and 15:4x): LG's table gives Chromium 79 for webOS TV 6.x and hardware decode for HEVC, VP9 and AV1 at 4K and 60 frames; the chip `mt5889` is documented by nobody, community data reads 4 Cortex-A73 at 1.30 GHz beside 3 GB on other makers' sets.

**Not verified, not done (and why):**

- **Which thread of the browser burns the CPU while a YouTube page is open.** The browser was closed when the set came back (18:26), and the pass of 18:26 lost its thread and process sections to two defects of the script (section d).
- **The version of the engine in the set's binary** (the second probe script was never run) and whether `youtube.com/tv` runs on this engine: not read.
- **What kept the set saturated at 13:00**, two and a half hours after its last playback: no per-process CPU was read then.
- **Why the set fell silent between 13:02 and 13:11** (its ports 22, 3000 and 3001 silent until at least 14:57, back in a new boot at 15:27): switched off by the owner or hung, not known.
- **What the installer of the set did after the watch gave up at 90 s** (its progress, its writes): not read.
- **That the 2,050 MB on `mmcblk0p54` are the watch's copies alone:** an inference from the count of its reaches and the date of the copy, not an accounting per run.
- **The thermal state under playback** (66 °C at rest only), the share of memory the compressed swap pool holds, and the cost of the dashboard page in WebOS Chromium on the set.
- **No fix of the watch, no change on the set:** the owner asked for a diagnosis, and for this report and a wait.

## a) FULLY DONE

1. **The diagnosis, answered in chat and written into the runbook:** `docs/services/lg-tv.md`, the section "The native browser and YouTube (why it is slow)" (12 paragraphs, line 142 on; `dprint fmt --stdin` over the file gives identical bytes at 18:50; `bash scripts/check-doc-links.sh` ends with `OK`). Evidence: the figures of the scope.
2. **The structural cause, measured:** the set's own services want 1,260 MB resident or swapped and about 946 MB of them fit, so it swaps with nothing open (344 MB), and it spends at least a third of its four cores at rest. A YouTube page in the browser adds about 480 MB and the four runnable threads read at 13:00.
3. **Two causes ruled out by the set's own record:** software decode (the log names the hardware decoder behind the browser) and the network (no blocked video name, −37 dBm and 780 Mbit/s on the Wi-Fi).
4. **The acute cause, measured and timed:** the hook watch pushed its 118 MB package at 10:32:06 CET, in the middle of the owner's playback; 412 of the day's 502 late video frames fall in the six minutes after; from 10:42 the set did not answer the watch again in that boot. In the evening boot the same step wrote 2,050 MB in three hours.
5. **The swap device named:** compressed memory (`dm_eswap`), the partition under it idle; the "flash" reading of the first answer corrected.
6. **The load of the set interpreted:** 33 is its rest (32 driver threads in `D`); the reading of load 36 as a swap storm corrected.
7. **The chip:** documented figures added with their source and the undocumented ones labeled as community data.
8. **Rows:** the blocked library row narrowed to what is open (`docs/todo/desktop.md`); one ready row minted in `TODO_LIST.md` and `docs/todo/desktop.md` for the watch's install step; the sources point here and at the runbook.

## b) PARTIALLY DONE

1. **The live leg of the diagnosis.** Done: memory by category, swap by process, rest load and task states, the swap backing, the Wi-Fi link, the eMMC writes, the set's log of the playback. Open: the thread and process profile of the browser **while a page is open** (the browser was closed at 18:26), the engine version from the binary, thermal under playback. Blocker: a browser open on the set is the owner's hand, and the owner watching something when probes run. Effort: S (two runs of the two scripts in `~/.cache/tv-browser-perf/`, 40 s).
2. **The watch's install step.** Measured (2 GB an evening, one stall), row minted, not changed. Effort: M (a stamp on the set, the copy's removal in the failure path, a note with the set's load, one leg each in `tests/test-television-hook-vm.nix`).
3. **The status-report skill's steps for this repository.** Step 3 (a "Latest snapshot" row) and step 4 (`scripts/docs-index-check.sh`) do not fit this repository: `docs/status/README.md` is a list of headings, one block per report, and the script does not exist. Followed: the report, its row at the top of that file. Not run: the script (absent).

## c) NOT STARTED

1. **The fix of the watch** (stamp of a failed pin, removal of the copy, the load in the note, the legs): the owner asked for a diagnosis and a wait; the row is ready for the pool or for this session on a word.
2. **The owner's trials:** the TV app at `youtube.com/tv` in the native browser; the desktop site in WebOS Chromium (once its install works); the homebrew `youtube-webos` (the decision row "Browser and home screen on the television", `docs/todo/desktop.md` line 238, not updated by this session).
3. **A `television-read` app in the tree:** the one read-only pass that this session built by hand in three tries (budget, rest load, swap by process, CPU by process, eMMC by partition, the Wi-Fi link, the late-frame census), with its legs on the stand-in of the set.
4. **The routing row of `AGENTS.md`** for the television's browser: it names two sections of the runbook and not the new one. Skipped on purpose: the row sits in a table of a hot shared file, and the formatter run needs the copy-first pass.
5. **`docs/DOMAIN_LANGUAGE.md`:** no term was coined; "rest load of the set" and "TV app" would be candidates once the owner's trial settles whether the TV app is used.
6. **Pulling the set's log with the watch:** the evidence of the morning survived in ramfs by luck; a copy at each run would keep the next one.
7. **Reading what keeps the set busy after a playback ends,** and what `admanager`, `iconnectivity` and `memchute` do at a share of a core each at rest.

## d) TOTALLY FUCKED UP!

1. **The hook watch of the television writes 118 MB to the set's eMMC at every run that reaches it, and fails at every one.** Since 2026-12-25 the install of WebOS Chromium 1.1.39 ends with `still at 1.1.38 after 90 s`; the copy stays (`apply.sh:285` writes it, `:288` removes it only on success), and nothing remembers the failure, so the next run (ten minutes) copies it again. On 2026-12-31: the push at 10:32 fell into the owner's playback (412 late frames in six minutes, the set not answering the watch afterwards), and the evening boot saw 2,050 MB written to `/mnt/lg/appstore` in three hours, 95% of the set's writes. Severity: a stall of the owner's video every ten minutes while the set is on, eMMC wear, a failed unit and a toast every ten minutes. Root cause: known (no memory of a failed install in `install_browser`). Mitigation: none live; the timer runs on. This is the tree's doing, not the set's.
2. **My first answer read load 36 as a swap storm.** The set's load is 33 at rest (32 driver threads sleep in `D` at all times); 36.6 is four of four cores busy, which is CPU saturation, not 36 waiting tasks. Corrected in the runbook at 18:50; the chat answer of 15:49 still carries the old reading and this report is the correction.
3. **My first answer named flash swap.** `eswap` is compressed memory; the partition under it took no I/O. Corrected in the runbook; the wear on the eMMC comes from the watch's copies, not from swap.
4. **Two probes of mine were broken on first use.** `read -r st < /proc/<pid>/status` reads the first line of the file, so the memory-by-category and per-thread sections came back with zeros at 18:26; `join` does not exist on the set, so the per-process CPU section was empty; a third script at 18:33 repaired three sections with `cat` and an `awk` join, and the per-thread delta is still owed. A `case` pattern with a space failed `bash -n` locally before anything ran on the set (caught before the third pass).
5. **My first probes were careless with the set's memory.** The pass of about 13:00 started about 1,200 `awk` processes in two ssh sessions on a set with 25 MB free, without a `date` at either; the set fell silent within minutes (cause not proven: the watch had failed it for two and a half hours before). The first reading of the user agent was the wrong one (the web-app agent), corrected from the access log.
6. **The set is oversubscribed by its maker:** 1.30 GiB with 196 MB held by the video pipeline, its own services wanting 1,260 MB and a third of its cores at rest, 344 MB in compressed swap with nothing open, `netflix`, `homekit`, `admanager` and `cobalt` resident. Not fixable from here beyond removing services, which is the owner's risk to take.
7. **The status-report skill is stale for this repository** (its index step names a row shape and a script that do not exist here): every report written from it in this repository skips two of its steps without saying so.

## e) WHAT WE SHOULD IMPROVE!

1. **The watch's install step.** Impact: a stall and a failed unit every ten minutes the set is on. Fix: a stamp on the set naming the package (its hash) whose install failed; the next runs compare and retry only when the pin changes (the message names the stamp and how to clear it); the copy is removed in the failure path; the run's note carries the set's `/proc/loadavg`.
2. **A read of the set that costs one command.** Impact: this session needed three scripts and two repairs. Fix: `nix run .#television-read`, read-only, the seven sections above, written for BusyBox (no `join`, `cat` not `read`, no `ip`), one ssh session, a `date` first; legs on the stand-in in `tests/test-television-hook-vm.nix`.
3. **Probe discipline for a box at its memory edge.** Impact: the set went silent after my heaviest pass and the best window was lost. Fix, three rules: the first connection takes the widest read in one session (there may be no second); shell builtins over forks, one process per section at most; every probe starts with `date` on both ends.
4. **Evidence from the set.** Impact: the log that settled the cause lives in ramfs and rotates every few hours. Fix: the watch copies `/tmp/var/log/legacy-log*.gz` to evo-x2 at each run (a few hundred KB), or a flag makes one run do it.
5. **A "does not answer" that says why.** Impact: a busy set and a switched-off set read the same in the watch's journal. Fix: the watch's note carries what it got (a connect refusal, a timeout, a session that opened and stalled) and the load when a session opens.
6. **The runbook's older line on the browser's agent** (the "Chrome 87" fact near line 258) should point at the new section, so the two readings are read together.
7. **The skill against the repository.** Impact: two steps of every status report are skipped in silence. Fix: the skill's index step names the repository's shape (a heading block per report in `docs/status/README.md`) or delegates it; `scripts/docs-index-check.sh` is either written or struck from the skill.
8. **Rows that fail for days need a cost.** The failed install was an open row since 2026-12-26 with no figure on it; the first figure (2 GB an evening, one stall) took three reads. A `[ready]` row about a failing periodic step could ask for its cost to the first session that touches it.

## f) UP TO 50 THINGS TO GET DONE NEXT

1. Fix the watch's install step: stamp of the failed pin, retry on a changed pin, removal of the copy, the set's load in the note, one leg each in the VM test. Impact: Critical. Effort: M. Bug.
2. Until that is deployed, stop the pushes on the live host (question 3). Impact: Critical. Effort: S. Bug.
3. Read the browser's threads and processes while a YouTube page is open (the set on, the page open, two runs of the kept scripts). Impact: Critical for the last gap of the diagnosis. Effort: S. Quality.
4. Read the engine version from the set's binary (the kept second script). Impact: Medium. Effort: S. Documentation.
5. The owner's trial: `youtube.com/tv` in the native browser, and whether its page runs on this engine. Impact: High. Effort: S. Decision.
6. The owner's trial: the desktop site in WebOS Chromium, after its install. Impact: Medium. Effort: S. Decision.
7. The install of WebOS Chromium 1.1.39 itself (the `luna-send` call, the service client's answer): the open row "the apply script names a failed session". Impact: High. Effort: M. Bug.
8. Decide on the homebrew `youtube-webos` (row "Browser and home screen on the television", `docs/todo/desktop.md` line 238). Impact: Medium. Effort: S. Decision.
9. Write `television-read` (item e 2) with legs on the stand-in. Impact: High. Effort: M. Feature.
10. Let the watch copy the set's log at each run (item e 4). Impact: Medium. Effort: S. Quality.
11. Make "does not answer" say what the watch got and the set's load (item e 5). Impact: Medium. Effort: S. Quality.
12. Add the new section to the routing row of `AGENTS.md` (copy-first formatter pass on the file). Impact: Low. Effort: S. Documentation.
13. Point the runbook's older agent line at the new section (item e 6). Impact: Low. Effort: S. Documentation.
14. Read what keeps the set busy after a playback ends (per-process CPU of the set in that state). Impact: Medium. Effort: S. Quality.
15. Read the share of memory the compressed swap pool holds (a node under `/sys` or debugfs of `dm_eswap`). Impact: Medium. Effort: S. Quality.
16. Read the set's temperature under playback. Impact: Low. Effort: S. Quality.
17. Read what `admanager`, `iconnectivity` and `memchute` do at rest (their log lines; whether the blocked names of LG's ad platform make them retry). Impact: Medium. Effort: M. Investigation.
18. Decide whether services of the set may be stopped (`admanager`, `homekit`, airplay): a risk, the owner's. Impact: Medium. Effort: S. Decision.
19. Read the cost of the dashboard page in WebOS Chromium on the set (the set as the desk's second screen). Impact: Low. Effort: S. Quality.
20. The watch's connect step: a longer wait when the set is busy, with the load printed. Impact: Medium. Effort: S. Quality.
21. Coin the terms "TV app" and "rest load of the set" in `docs/DOMAIN_LANGUAGE.md` after the trial of item 5. Impact: Low. Effort: S. Documentation.
22. Correct the status-report skill's index step for this repository (the `SKILLS` repository; a commit there). Impact: Medium. Effort: S. Quality.
23. Sweep the tree for other periodic steps that copy a large file to a small device without remembering the result (the Pi's benchmark toolchain is copied once per run of a bench; anything else?). Impact: Medium. Effort: M. Audit.
24. A Gatus check or a battery line for "the set answered ssh with a load above 40": decides whether a busy set should page. Impact: Low. Effort: S. Decision.
25. Read whether the stock YouTube app of the set is used at all (the owner's answer to question 2 decides the whole branch). Impact: High. Effort: S. Decision.

## g) QUESTIONS FOR THE OWNER (up to 3)

1. **When you say the browser is dogshit on YouTube, which is it: the picture stutters or drops frames, the page reacts slowly (scroll, pointer, the menu), or the page takes long to come up at first? And was the stretch around 10:33 the one you saw, or is it every time?** The set's own log holds one stall, in the six minutes after the watch's package push, and a clean half hour before it; I cannot tell which part you sat through.
2. **What should YouTube in the browser give you that the stock app does not (no recommendations feed, a second account, SponsorBlock, the D-pad of the remote)?** That decides between the TV app page, WebOS Chromium and the homebrew app; the rows exist and none is chosen.
3. **May I fix the watch's install step in this session, and until that deploys, stop `television-hook.timer` on evo-x2 by hand?** The timer also keeps the set's DNS, certificate and flags in place, so I would rather fix than stop; a hand-stopped timer is undone by the next deploy and named by the battery.

## Self-review

**What did you forget?**

- That the first connection to a failing device is the only one that can be counted on: the first two passes took the numbers that were easy (memory, load) and left the task states, the process list by swap, the date and the engine version for a third pass that only came three hours later, after the owner had switched the set off and on.
- That the set's log exists: the runbook says the set keeps no journal and names `/tmp/var/log/legacy-log`; it answered the two open questions (hardware decode, when the stall was) in one read, and I came to it at 18:38 after five other reads.
- A `date` on every probe: the passes of the morning are placed at "about 13:00" by one later clock reading.
- The status report at the end of the diagnosis: the first close-out named the runbook section as the record and wrote no report; the owner had to ask.
- That the owner's TV is the owner's: the probes of the evening ran while the set was on and in the owner's reach, and the pass of 18:33 spent about 9% of a core there for 35 s; said in the scope, not asked before.
- The routing row of `AGENTS.md` and the cross-reference in the runbook (items f 12 and 13).

**What could you have done better?**

- Take the log of the set before the network: it cost one `zcat | grep` and it, not the replay from evo-x2, is the proof of what the set does with a video.
- Read `/proc/loadavg` at rest before reading anything into its value under load: the D-state census of 18:26 overturned the first answer's central inference in one line.
- Write the probe for the box it runs on: BusyBox without `join`, `read` taking one line, a `case` pattern without a space; `bash -n` on evo-x2 caught one of the three.
- Not publish the first answer's two wrong readings in chat before the rest reading existed; say "three figures are open" instead of closing the story.
- Keep the probes to one ssh session and builtins; the morning's two sessions forked about 1,200 processes on a set with 25 MB free.
- Read every generated row back before it goes into a tracked file, as the queue header asks: the narrowed library row was built with a shell suffix pattern whose `**` was a glob and not the literal `**Source:**`, so the installed line held the source alone (the title and the body gone); the count of the diff's lines was what I expected (3), the content was not read, and the next read (19:08) found it. Repaired at 19:14 by line number, head and tail read back. The gates after the repair are in the close-out of this report.

**What is still open?**

- (b) 1 and 2, every item of (c), the three questions of (g), and the correction of the chat answer of 15:49, which this report and the runbook carry.

## Harvest ledger

- Minted: `TODO_LIST.md` (after the row "the stand-in of the set becomes one module of the tests") and `docs/todo/desktop.md` (after the row of the apply script) — "Television: the hook watch copies the 118 MB browser package at every run and leaves it after the failed install: push once per pin, remove the copy, and name a busy set in the note" (`[ready]`). The queue's rule that a session closes as many rows as it mints is met by its exception, a live failure: the watch failed at every run the set answered, and the next evening push is ten minutes away.
- Narrowed: `docs/todo/desktop.md`, the blocked row of the live read (library only, never in the queue) — its title now "Television: read the native browser's threads while a YouTube page is open, on the set"; its source is this report.
- Deliberately not harvested: item f 1 is the minted row; items f 2 and f 25 wait on the owner's answers (the questions of (g)); items f 5, 6, 8 and 18 are decisions that already have their row ("Browser and home screen on the television", `docs/todo/desktop.md` line 238, not edited by this session); items f 12, 13, 20, 21 and 22 are documentation and small tooling named here for the next session; items f 4, 14 to 17 and 19 are reads that need the set on and belong to the narrowed row; item f 23 is an audit with no owner yet; item f 24 is a question without a reading behind it.
- Not updated, on purpose: the row of the apply script (`TODO_LIST.md` and `docs/todo/desktop.md`): its text is the 2026-12-26 one and its legs cover the removal of the copy; the cost measured today is in the new row beside it.
