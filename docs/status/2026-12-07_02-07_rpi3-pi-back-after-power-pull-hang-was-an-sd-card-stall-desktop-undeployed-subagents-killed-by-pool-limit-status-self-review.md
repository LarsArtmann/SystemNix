# rpi3-dns is back after the owner's power pull; the hang ended in an SD-card host stall, not a proven memory death; the labwc desktop is still not deployed; four subagents died on the Z.ai pool limit (status and self-review, 2026-12-07 02:07)

**Read this first.** The Pi is up again (boot 2026-12-07 00:48:17, answering SSH and DNS at 02:20), but it still runs the
old system: the labwc desktop with the capped Helium has been in tree since `ce51202bf` and was never deployed. The hang
of 2026-12-06, which I caused with a browser test and which ended only when the owner pulled power, was not the memory
death I had written down: the hung boot's journal holds no OOM-killer line and ends in an SD-card host stall. Four of my
subagents died on the Z.ai five-hour limit and left three unverified edits in master. In this continuation nothing was
deployed and nothing was started on the Pi beyond two read-only probes. I am waiting for the owner's answer to section g.

This is the second report of the session on `rpi3-dns` (Raspberry Pi 3, DNS failover peer of evo-x2). The first is
`docs/status/2026-12-06_20-28_rpi3-desktop-labwc-helium-in-tree-pi-hung-eight-hours-by-uncapped-browser-test-status-self-review.md`
(now with an addendum). Owner ask that this session serves: "just use a UI for the PI that is gonna work and can run
Helium!", then "get this all done! You are the manager, not a worker", then, after the subagent pool died, "resume!".
Time span: 2026-12-06 10:12 to 2026-12-07 03:43. The session was cut for length at about 02:00 and continued from its
summary; every timestamp below comes from a log, a file or a command output, never from memory alone.

The three questions of the ask, answered in one place:

- **What did I forget?** To tell the owner at once that a production node was down (d.2). To read the device's journal
  before writing a cause into rows and docs (d.1, d.6). That a probe started as root runs outside the session slice I
  had designed (e.2). That subagent edits reach master through the auto-commit daemon the minute they are written (d.3).
  That two strangers' sessions sit on the Pi and that the hang evidence is perishable (d.7, d.8).
- **What could I have done better?** Deploy the capped configuration first and test inside it, instead of testing with
  ad-hoc caps on the DNS node. Stop at 12:27 and say "the Pi is down, pull power", which would have made the deploy
  possible twelve hours earlier. Run at most two eval-heavy subagents at a time, each in its own worktree, each with a
  step log. Check every subagent output myself before counting it (d.3, e.5).
- **What can I still improve?** The rules in section e, the stall escape for the Pi (f.19), the documentation of what was
  learned (f.20 to f.22), and the deploy itself once the owner answers (f.6 to f.12).

**Scope.** HEAD `25745d678` at 03:43:06 (`git rev-parse --short HEAD`). This continuation started at 02:07:46 on
`7846b4fef`; the daemon committed its five edited files as `64cc8c988` (03:06:25).

- *Verified in this continuation by fresh commands:* the Pi's state at 02:20 and 02:29 (two read-only SSH probes,
  `~/.cache/rpi3-ui/probe16.sh` and `probe17.sh`); the forensics lines of the hung boot, re-read from the saved probe
  outputs `probe13.out`, `probe14.out`, `probe15.out`; `bash -n scripts/rpi3-deploy.sh` rc 0, 178 lines; the CHANGELOG
  entry present at line 9 (first 500 characters read); the fixture's `niri` lines by grep; `git log` and
  `git diff --stat ce51202bf HEAD` for `platforms/nixos/rpi3/desktop.nix` (unchanged since `ce51202bf`);
  `scripts/check-todo-system.sh` rc 0 at about 02:34 ("OK: TODO queue/library structure clean"; WARNs: 3592 open queue
  rows against the cap 3555, 134 unharvested reports); `git worktree list` after the removal (no `rpi3-ui` entry).
- *Carried over from the earlier part of this session through its summary, each backed by the artifact named beside it,
  not re-run now:* the vc4 root cause (sysfs, Mesa source), the labwc pixman measurements, the Helium aarch64 store
  path, the built toplevel `a2j5i7pgk…`, the 12:03 Helium measurement, the subagents' reports on
  `docs/agents/desktop.md` and FEATURES.md.
- *NOT verified, and why:* the desktop on the real HDMI output, capped Helium under the production caps, the audio path,
  `helium-open`, the window rule's app-id, portal and autostart ordering (need a deploy; the owner said wait);
  `scripts/rpi3-deploy.sh` beyond `bash -n` (the subagent died before testing it); the mutation proof of the fixture
  legs (never run); the CHANGELOG text beyond its first 500 characters; FEATURES.md rows 48, 65, 542; that evo-x2 kept
  the `.53` address and answered DNS while the Pi was down (not read); the health of the SD card and the PSU in the new
  boot (not probed); who owns the two root sessions on the Pi (three attempts, section g); the other Pi session's
  changes of `97e5d63b2` (file list read, content not); whether the test store paths survived the `nix-gc` run at boot.
  Nothing was deployed, started, stopped or written on the Pi in this continuation.

## a) Fully done

| # | What | Evidence | Scope |
| --- | --- | --- | --- |
| 1 | Why the Pi has no hardware GL: the kernel's V3D component never probes (`3fc00000.v3d` waits for `soc:firmware` and `soc:power`), so Mesa's vc4 driver aborts and GBM ends in software; even a bound V3D would give GLES 2.1, unusable by wlroots and Chromium | Pi sysfs and niri's journal (`Couldn't get V3D IDENT0: No such device`), Mesa 26.3.1 `vc4_screen.c:405-447`; bullet in `docs/agents/desktop.md` (`ad80c05d9`) | knowledge, Pi |
| 2 | labwc 0.20.2 renders on the Pi headless with `WLR_RENDERER=pixman`: up in 0.47 s, 89 CPU ticks per 9 s with one terminal; left to itself it wastes 7.5 s on failing EGL and picks Vulkan on lavapipe at 363 ticks | two screenshots viewed (`~/.cache/rpi3-ui/pi/shot-*.png`), labwc logs on the Pi | measurement, Pi |
| 3 | Helium builds for aarch64 from `github:schembriaiden/helium-browser-nix-flake` | `/nix/store/cmjhf58qhj3sj0zjxd0krd9vvkwzwvhl-helium-0.22.6.1`, 420 MB, `build-test.log` | package knowledge |
| 4 | Test closures copied to the Pi's store: labwc, grim, mesa-demos, cage (14 s) and Helium (18 paths, 57 s) | `copy-small.log`, `copy-helium.log` | Pi, test only |
| 5 | `platforms/nixos/rpi3/desktop.nix`: labwc with the pixman renderer in the greetd wrapper, `labwc-session.target`, `user-1000.slice` at `MemoryHigh=250M MemoryMax=310M MemorySwapMax=0`, user unit `helium.service` (`MemoryHigh=190M MemoryMax=260M MemorySwapMax=0 OOMScoreAdjust=900`), `helium-open` with Pi waits, desktop entry, mime defaults; niri gone | in master as `ce51202bf`, unchanged since (`git diff --stat` empty at 02:27); built in a worktree: toplevel `a2j5i7pgk…`, statix and deadnix green, generated units read from the toplevel; **not deployed** | `platforms/nixos/rpi3/desktop.nix` |
| 6 | First Helium run on the Pi measured (12:03, default flags, unit cap only): six processes, about 320 MB RSS, zram from 326 MB free to 0.8 MB, 88 MB of dnsblockd pushed to swap, first surface at +22 s, three portals plus PipeWire and WirePlumber started lazily (about 110 MB more) | `probe9-default.out`, `probe11.out` | measurement; the reason for the caps |
| 7 | Hang forensics of the hung boot `f461d3b4…` (read 2026-12-07 01:26, lines re-read at 02:33): last line 12:19:30; hung-task line 12:18:46; zero OOM-killer lines; zero I/O-error lines; stack `mmc_rescan → mmc_sd_detect → mmc_get_card → __mmc_claim_host`; dnsblockd `tracking database health check failed: context deadline exceeded` at 12:15:00; my test's SSH session opened 12:12:48 | `probe13.out`, `probe14.out`, `probe15.out` | knowledge, section d.1 |
| 8 | Pi back and healthy: boot `aaa5c444…` at 00:48:17, uptime 5506 s at 02:20:03, 0 failed units, greetd active with `NRestarts=0`, dnsblockd and keepalived active, `dnsblock.home.lan` resolves | `probe16.sh` output | status |
| 9 | Wrong premises corrected in all five surfaces: the "memory livelock" row (title and ask) in `TODO_LIST.md` and `docs/todo/stability.md`, the "12:22 hang" row in `TODO_LIST.md` and `docs/todo/desktop.md`, the deploy row's blocker; bullet 125 of `docs/agents/desktop.md` marked CORRECTED; addendum on the 20-28 report | `64cc8c988`; `scripts/check-todo-system.sh` rc 0 | docs and queue |
| 10 | Leftover worktree `~/.cache/rpi3-ui/fixture-wt` removed (clean, at `f7c05ad19`) | `git worktree remove` rc 0, `git worktree list` shows no `rpi3-ui` entry | cleanup |
| 11 | Earlier in the session: `docs/agents/desktop.md` bullets 123 to 126, FEATURES.md row 39, AGENTS.md host row, decision row "niri on the Pi has no outputs" ticked, harvest log on the 05-08 report, the 20-28 report | `ad80c05d9`, `2e333d811` | docs |
| 12 | Attribution attempt for the two root sessions on the Pi: both are interactive `crush -y` (no arguments) under a login `-bash`, cwd `/root`, logind sessions 6 (pts/2) and 21 (pts/3), from 192.168.1.22 | `probe17.sh` output at about 02:29 | section g, question 1 |

## b) Partially done

| # | What works now | What is open | Blocker | Size |
| --- | --- | --- | --- | --- |
| 1 | The labwc and Helium desktop builds and is in master (a.5) | Deployed, seen on HDMI, capped Helium measured, `helium-open`, audio, app-id, portal, autostart order: none of it | owner (g.1, g.2) | M |
| 2 | `scripts/rpi3-deploy.sh` (178 lines, `1676034f8`): re-exec with `RPI3_DEPLOY_LOGGED` and `tee` to `~/.cache/rpi3/deploy-<ts>.log`, a `triage()` function on a non-zero `nixos-rebuild`; `bash -n` rc 0 | Never built as a derivation (shellcheck, the SC2329 trap for functions only passed as arguments), the refusal path and the stub triage test never run; whether the `deploy-rpi3` app runs this script was not checked. Written by a subagent that died before reporting | none | S |
| 3 | Labwc legs in `tests/test-dns-blocker-render.nix` (`40cc4fc75`): greetd wrapper assertion (lines 739 to 751), niri-off assertion (758 to 763) | The mutation proof (each leg must fail on its mutation) never ran; scratch at `~/.cache/rpi3-ui/fixture/mutation.nix`. The one remaining grep hit for `rpi3.programs.niri.enable` (line 760) is the `!` form inside the labwc assertion, so it is intended, not a leftover | none | S |
| 4 | CHANGELOG entry present (line 9: "The Pi's desktop moves from niri to labwc with a memory-capped Helium (2026-12-06, in tree since `ce51202bf`, NOT deployed)") | Text beyond the first 500 characters not compared with the facts, and it predates the stall finding | none | S |
| 5 | `~/.cache/rpi3-ui/verify-desktop.sh` and `pi/verify-desktop.pi.sh`: written by a subagent, `bash -n` and shellcheck clean per its report, refuses without `PI_DESKTOP_VERIFY=1` | Never executed against a Pi; lives in a cache directory, not in the repo | deploy | S to run, M to move |
| 6 | `docs/agents/desktop.md` bullets, FEATURES.md row 39, AGENTS.md host row | Runbook `docs/services/rpi3-dns.md` (still "niri desktop", verify line `journalctl -t niri-session`), FEATURES.md rows 48, 65, 542, lessons for `docs/agents/nix-flakes.md`, the stall lesson in AGENTS.md | none | M |
| 7 | Coordination with the other Pi session: its later work is in HEAD as `97e5d63b2` (12 files, 01:29: `platforms/nixos/rpi3/default.nix` +72, `systems/rpi3-dns.nix` +7, netbird, signoz, gatus, a 523-line rpi3-dns dashboard); the lock floats nixos-hardware `274a526 → 14eac95` and the helium flake `4c3bc15 → 77fc193` | Whether those changes are meant to deploy, and whether they evaluate: not verified by me; the Pi already runs `dnsblockd-otel-observer.timer` each minute | owner (g.2) | S |
| 8 | Stall guard: two drafts in `~/.cache/rpi3-ui/guard/` (`module.nix`, `expected-body.sh`) | Never created in the repo; the drafts watch a memory threshold, which would not have caught this hang; redesign needed | none | L |
| 9 | Test leftovers on the Pi: `/home/lars/.cache/labwc-test/` and five test store paths (Helium alone 420 MB) | Unknown whether `nix-gc` at boot removed them | none | S |

## c) Not started

| # | What | Why not | Priority |
| --- | --- | --- | --- |
| 1 | Deploy the desktop to the Pi and see it on the HDMI output | owner said wait; g.1 and g.2 open | the owner's main ask |
| 2 | Capped Helium under the production caps: start through the user manager, `MemoryPeak`, time to first window, dnsblockd's swap, `dig` latency; one deliberate run past the limit | needs 1 | critical |
| 3 | `helium-open`, audio path, app-id of the window rule, gtk portal and file dialogs, autostart-to-target order | needs 1 | medium |
| 4 | Stall escape for the Pi: hardware watchdog, a write+fsync probe with a timeout, a memory leg, pstore, a VM test that stalls a device | the drafts are wrong for this hang | high |
| 5 | Runbook, nix-flakes lessons, FEATURES rows 48, 65, 542, stall lesson in AGENTS.md | queued in the doc row; not begun | high |
| 6 | Save the hung boot's journal window from the Pi to evo-x2 | its journal file is damaged (`…journal~ is truncated, ignoring file` at every `journalctl` start); timestamp-scoped reads still worked at 01:26; a vacuum or rotation loses it | high, perishable |
| 7 | SD card and PSU health in the new boot (kernel log for mmc resets and under-voltage; the card is a SanDisk `SC32G`, date code 11/2017) | not probed | high |
| 8 | dnsblockd's memory on the Pi (RSS 336 MiB at 02:20; swap 249 MiB at 01:26, 70 MiB at 02:20) and what the 310M desktop slice leaves beside it | not analyzed | medium |
| 9 | Cost of `dnsblockd-otel-observer.timer` on the Pi (`OnUnitActiveSec=60s`; 11.2 to 11.4 s wall and 1.5 to 1.7 s CPU per run in the 02:18 and 02:19 journal lines; five logind sessions for `lars` per run by my 01:26 note, not re-measured) | other session's feature | medium |
| 10 | Did evo-x2 keep the `.53` address and answer DNS from 12:17 to 00:48 | not read | medium |
| 11 | `verify-desktop.sh` into `scripts/`; cleanup of `~/.cache/rpi3-ui/` | after the desktop is proven | low |
| 12 | Pi clock: it reads epoch at boot until time sync (`uptime` and `who -b` lie), so journal lines before the jump carry wrong times | noticed, not analyzed | low |

## d) Totally fucked up (or close)

**d.1 The Pi hung because of my browser test, and the owner had to pull power.** On 2026-12-06 between 12:15 and 12:17 the
box stopped serving; it answered ping, SSH accepted TCP and never sent a banner, DNS was gone. It came back at
2026-12-07 00:48:17, about twelve and a half hours later. Severity: the DNS failover peer was absent for that whole
time; whether evo-x2's clients saw any DNS gap is not verified (c.10). Trigger: my second Helium test, started 12:12:48
from an SSH probe as root, default flags, a cap on the unit only, swap allowed, on a box whose root device is an SD
card. Mechanism, as far as the evidence goes: the hung boot's journal holds zero OOM-killer lines and zero I/O-error
lines; `dnsblockd` failed its tracking-database health check at 12:15:00 (`context deadline exceeded`); at 12:18:46 the
kernel reported `task kworker/2:2:464317 blocked for more than 120 seconds` in
`mmc_rescan → mmc_sd_detect → mmc_get_card → __mmc_claim_host`, so that worker had been stuck since about 12:16:46, and
the journal's last line (12:19:30) is the end of that stack dump. Last recorded state: an SD-card host stall. Physical
suspect: the card (SanDisk `SC32G`, 11/2017) or the PSU, not examined. Mitigation: none in place (no armed watchdog, no
stall guard, no remote reset); the rule "nothing memory-hungry or SD-heavy outside a capped slice" is in
`docs/agents/desktop.md` bullet 125. **Corrections of my own earlier claims:** the 20-28 report said "since about
12:22" and "cause unknown", and three rows said "memory livelock" with a memory-threshold guard as the fix. The test
as the trigger stands; memory as the mechanism was never proven and the journal points elsewhere. Corrected today
(addendum on the 20-28 report, five row surfaces, bullet 125; `64cc8c988`).

**d.2 I told the owner eight hours late.** The 20-28 report records the Pi as down at 12:27 and at every later read, and
"one idle gap from 14:10 to 20:28 with no action from me"; the first written notice that the box needed a power pull
was that report at 20:28. Root cause: I treated a production outage as a finding to write up later instead of ending
the turn and saying it. Mitigation: the sentence "tell the owner at once when a production node goes down" is now in
bullet 125; it belongs in AGENTS.md (f.21).

**d.3 The manager phase had a single point of failure.** Four eval-heavy GLM-5.4 subagents ran in parallel on one
rate-limited pool; all four died with "Usage limit reached for 5 hour. Your limit will reset at 2026-12-07 08:02:25".
Their half-finished edits were already in master, because subagent writes land in the shared tree and the daemon
commits with `--no-verify` within minutes: the deploy script (`1676034f8`, never built), the fixture legs (`40cc4fc75`,
mutation proof never run), the CHANGELOG entry (text unchecked); the guard module was never created. No step logs
under `~/.cache`, no report after each step, no fallback. Severity: three unverified edits sit in master and read as
done; a later session that trusts them deploys with an untested script.

**d.4 The owner's main ask is not delivered.** "A UI for the Pi that works and can run Helium" has been in tree since
14:43 on 2026-12-06 (`ce51202bf`) and the Pi has been back since 00:48, and `user-1000.slice` still reads
`infinity infinity` there (02:20). It is not deployed now because the owner's standing instruction for this report is to
wait, and because g.1 and g.2 are open (two foreign root sessions on the Pi, the rev choice). Had I ended the turn at
12:27, the deploy could have happened about twelve hours earlier.

**d.5 This session ran out of context.** It was cut for length at about 02:00 and continued from a summary. Every claim
from before that point is carried through that summary (it names the artifact that proved each one; today I re-read
only the files listed in the scope). The split "manager, not worker" was not real: I dispatched and also did the
critical path myself in one context.

**d.6 My own docs carried a wrong mechanism for six hours (fixed today).** Bullet 125 placed the zram exhaustion and
the hang next to each other so that memory read as the cause; the "give the Pi a way out of a memory livelock" row was
`[ready]`, so the pool could have dispatched an agent to build a memory-threshold guard that cannot catch this hang.

**d.7 Two sessions that are not mine sit on the Pi as root.** `crush -y` on pts/2 since 00:52 and on pts/3 since 00:58,
both from 192.168.1.22, 61 and 82 MiB RSS on a box with 216 to 225 MiB available (about 16 percent of its RAM for two
terminal clients), plus a third root session without a tty (logind session 12). Risk: memory on the DNS node, and a
collision with any deploy. Not identified: `getent hosts 192.168.1.22` answers nothing, `rg '192\.168\.1\.22'` over
docs, modules, lib, platforms and systems has no hit, the command lines say only `crush -y`.

**d.8 The evidence of the hang is perishable.** The Pi prints `Journal file /var/log/journal/…/system@…journal~ is
truncated, ignoring file` at every `journalctl` start; timestamp-scoped reads still worked at 01:26, but nothing
copies that window off the box (c.6).

**d.9 Standing, not caused here:** open queue rows 3592 against the ratchet cap 3555 (+37; it was 3589 at my last run
on 2026-12-06) and 134 unharvested reports with an §f section (gate output at about 02:34).

## e) What we should improve

| # | What is suboptimal | Impact | Fix |
| --- | --- | --- | --- |
| 1 | A production node going down during my work did not end my turn | 8 extra hours of outage (d.2) | Rule for AGENTS.md: the moment a production node is down or suspected down, stop and report in one paragraph; everything else waits |
| 2 | I tested a workload on the Pi with ad-hoc caps from an SSH probe as root, which runs in root's session scope, outside the slice I later designed | the hang (d.1) | Write and deploy the capped configuration first, then test inside it through the user manager; never from a root probe |
| 3 | I wrote a cause into rows and docs before the device's journal existed | three rows with a wrong premise, one bullet implying the wrong mechanism | No cause without the journal; write "cause unknown, evidence needed: …" and name the probe |
| 4 | I took a start time from a local file's mtime | a wrong time in a report | Times come from the device's journal |
| 5 | Subagents with write access in the shared tree, four in parallel, on one pool, with no step log | three unverified edits in master (d.3) | At most two eval-heavy subagents at a time; write access only inside a detached worktree, ported by the manager after review; a step log under `~/.cache/<topic>/` and a report after every step; the manager runs the named verification command on each output before it counts |
| 6 | The Pi has no way out of a stall that only a power pull ends | every future hang costs the owner a walk to the box | f.19: hardware watchdog plus a write+fsync probe with a timeout |
| 7 | SD-heavy steps on the Pi (a 420 MB closure copy, a deploy) run without an I/O health check | the hang class | a small write+fsync probe with a timeout before and after every heavy step, and a watcher that stops at the first slow one |
| 8 | One session did diagnosis, building, dispatching and documentation until its context overflowed | the cut at 02:00 (d.5) | split by phase: reach and forensics; deploy and verify; docs |
| 9 | My work rides in daemon commits with heuristic messages and no lint | six commits, no attribution | ask for commit permission at the start of a session that creates files (g.3) |
| 10 | Two sessions edit the Pi's configuration (`platforms/nixos/rpi3/default.nix`) | a deploy rev choice (g.2) | one owner per file per session; the second session ports its change after the first deploys |
| 11 | The hang's journal window exists on one damaged file on the Pi | the next hang is diagnosed from nothing again | export it now (c.6) |
| 12 | A Pi 3 as a desktop: no GPU usable by Chromium, 885 MiB of RAM, an SD card under load | software rendering and the SD stall class stay | ROADMAP, owner decision: a Pi 4 or 5 with a USB-SSD for the desktop, the Pi 3 as DNS failover only |

## f) Up to 50 things we should get done next

Ranked by impact. "State" says where the item lives: in a queued row, in the blocked deploy row, with the owner, or
deliberately not harvested (see the harvest log below). Nothing here was started in this continuation.

| # | Item | Impact | Size | Kind | State |
| --- | --- | --- | --- | --- | --- |
| 1 | Owner answers g.1 to g.3; unblocks items 4 to 14 | Critical | S | Decision | owner |
| 2 | Save the hung boot's journal window from the Pi to evo-x2 (`journalctl --since '2026-12-06 12:00' --until '2026-12-06 12:20' -o short-precise`, `--list-boots`, the new boot's kernel log for mmc resets and under-voltage) before a vacuum or rotation removes it | Critical | S | Stability | step 0 of rows 3 and 2 |
| 3 | Verify `scripts/rpi3-deploy.sh`: build its derivation (shellcheck), run the stub triage test, check the refusal path writes its log; then tick queue row 787 | Critical | S | Quality | queue row 787 (queued 2026-12-06), step in row 1 |
| 4 | Verify the labwc legs of `tests/test-dns-blocker-render.nix` by mutation: each new leg must fail on its mutation and pass unmutated (`~/.cache/rpi3-ui/fixture/mutation.nix`) | High | S | Quality | step in row 1 |
| 5 | Check the CHANGELOG entry (line 9) against the facts, the stall finding included | High | S | Docs | row 2 |
| 6 | Build the rpi3-dns toplevel from a frozen worktree at the rev the owner names (`248dd3ab6` or later): `nix build '.#nixosConfigurations.rpi3-dns.config.system.build.toplevel' --no-link` plus statix and deadnix; read the generated greetd wrapper, `user-1000.slice`, `helium.service` and `helium-open` | Critical | M | Feature | row 1 |
| 7 | If the helium flake float changed the store path, copy the Helium closure (about 420 MB) to the Pi in a quiet window, with a write+fsync probe of the SD card before and after | High | S | Ops | row 1 |
| 8 | Deploy with the verified script; read `~/.cache/rpi3/deploy-<ts>.log`: exit 0, greetd `NRestarts=0`, generation plus one, no failed unit | Critical | M | Ops | row 1 (blocked on owner) |
| 9 | Prove the caps before any workload: `systemctl show user-1000.slice -p MemoryMax -p MemorySwapMax` reads 310M and 0; `systemctl --user -M lars@` answers | Critical | S | Feature | row 1 |
| 10 | Picture on the HDMI output: labwc on the DRM backend, `HDMI-A-1` enabled, a `grim` screenshot or a photo by the owner | Critical | S | Feature | row 1 |
| 11 | Capped Helium through the user manager: `MemoryPeak`, time to first window, dnsblockd's swap before and after, `dig` latency while it runs; tune flags and limits from the numbers | Critical | M | Feature | row 1 |
| 12 | One deliberate run past the limit: Helium dies, dnsblockd keeps answering | Critical | S | Feature | row 1 |
| 13 | Run `PI_DESKTOP_VERIFY=1 bash ~/.cache/rpi3-ui/verify-desktop.sh` end to end; then move it into `scripts/` (port audit, shellcheck, the SC2329 trap) | High | S | Quality | row 1, then not harvested |
| 14 | `helium-open` on the Pi: the desktop entry, the mime defaults, the 40/120/120 s waits | High | S | Feature | row 1 |
| 15 | Audio path under labwc: PipeWire and WirePlumber up, the HDMI sink present, no errors | Medium | S | Feature | check after 10; not harvested |
| 16 | Chromium's Wayland app-id for the `Maximize` window rule | Low | S | Feature | check after 11; not harvested |
| 17 | gtk portal and file dialogs under labwc (uploads in Helium need them) | Medium | S | Feature | check after 10; not harvested |
| 18 | Autostart order: `graphical-session.target` against labwc being ready | Medium | S | Feature | check after 8; not harvested |
| 19 | Stall escape: arm the hardware watchdog (`systemd.watchdog.runtimeTime` on `bcm2835-wdt`, plus a reboot timeout); a timer whose service does a small write+fsync on the SD-backed filesystem under `TimeoutStartSec` and forces a reboot through SysRq on a timeout; a memory-exhaustion leg as a second trigger; pstore; a VM test that stalls a device (`dm-delay`) and must end in a reboot; drafts in `~/.cache/rpi3-ui/guard/` are reusable only in name | High | L | Stability | row 3 (queued; premise corrected today) |
| 20 | Runbook `docs/services/rpi3-dns.md`: desktop section for labwc, the hang as a known defect with its real shape, the vc4 finding, the verify lines, the deploy outcomes | High | M | Docs | row 2 |
| 21 | AGENTS.md: the stall lesson beside the three Pi deploy traps (heavy load plus heavy SD I/O ends in an mmc host stall; read the hung boot's journal before naming a cause) and the subagent rules of e.5 | Medium | S | Docs | mine, next session |
| 22 | `docs/agents/nix-flakes.md`: the module lessons (an attribute name derived from `config` reads null; `systemd.slices.<name>` takes the name without `.slice`; a new untracked `.nix` file breaks every eval of the host); FEATURES.md rows 48, 65, 542 | Low | S | Docs | row 2 |
| 23 | SD card and PSU: read the new boot's kernel log; decide on a replacement card tested off the DNS role (the card dates from 11/2017) | High | S to read, owner to replace | Hardware | owner decision, not harvested |
| 24 | dnsblockd's 336 MiB on an 885 MiB box beside a 310M desktop slice: measure during item 11, then decide on a limit or `GOMEMLIMIT` for the resolver | High | M | Decision | feeds the open "DNS versus Helium" decision of the 20-28 report; not harvested |
| 25 | `dnsblockd-otel-observer.timer` on the Pi: measure its cost per run and the logind sessions it opens; decide on a slower cadence | Medium | S | Quality | other session's feature; not harvested here |
| 26 | The two root `crush -y` sessions on the Pi: owner says whose; close them if an agent left them | High | S | Ops | g.1 |
| 27 | evo-x2's keepalived and DNS from 12:17 on 2026-12-06 to 00:48 on 2026-12-07: read the journal for master and backup transitions and confirm no DNS gap | Medium | S | Ops | one-off check, not harvested |
| 28 | With the other Pi session: are the changes of `97e5d63b2` meant to deploy; one deploy or two | Critical | S | Coordination | g.2 |
| 29 | Commit permission for this session's files | Medium | S | Process | g.3 |
| 30 | Cleanup: the Pi's `/home/lars/.cache/labwc-test/` and the test store paths once the deploy decision is made; `~/.cache/rpi3-ui/` on evo-x2 once the desktop is proven (keep `probe13/14/15.out`, they are cited) | Low | S | Ops | not harvested |
| 31 | Before the next Z.ai fan-out: the pool's limit resets at 2026-12-07 08:02:25; check it, then at most two eval-heavy agents | Medium | S | Process | no row |
| 32 | Pi clock at boot (epoch until time sync): check that services needing correct time are ordered after it | Low | S | Stability | noticed, not harvested |
| 33 | ROADMAP: a Pi 4 or 5 as the desktop, the Pi 3 as DNS failover only (e.12) | Low | Decision | Roadmap | owner |
| 34 | Tick the three rpi3 rows of this session as they close, and the pre-existing rpi3 rows of `docs/todo/desktop.md` | Low | S | Docs | queue hygiene |

Harvested in this report: nothing new. The session minted its three rows on 2026-12-06 (deploy, document, stall exit);
today their premises were corrected, and the deploy row stays out of the queue on purpose.

## g) Questions I cannot answer myself

1. **Two interactive `crush -y` sessions run as root on the Pi (pts/2 since 00:52, pts/3 since 00:58, both from
   192.168.1.22). Are they yours, or another agent's, and may I deploy while they are open?** The switch restarts
   greetd and the `lars` session and changes the system under those shells. Tried: reverse lookup of 192.168.1.22
   (no answer), a grep for that address across the repo's docs and config (no hit), the processes' command lines
   (`crush -y`, parent `-bash`, cwd `/root`).
2. **Which revision may go to the Pi?** Frozen `248dd3ab6` carries the desktop, the deploy script, the fixture legs and
   the docs, without the other Pi session's changes. A later rev adds `97e5d63b2` (12 files at 01:29: the Pi's
   `default.nix`, `systems/rpi3-dns.nix`, netbird, signoz, gatus, a 523-line rpi3-dns dashboard), which I have not
   verified. One deploy for both, or mine first? Without an answer I would build a frozen rev and not deploy.
3. **May I commit my own files with real messages (pathspec commits)?** The session's work sits in daemon commits with
   heuristic messages and no lint (`ce51202bf`, `ad80c05d9`, `2e333d811`, `40cc4fc75`, `1676034f8`, `64cc8c988`).

## Harvest log (§f, at authoring time)

No new row was minted: the session's cap of three new rows was reached on 2026-12-06, and the cap applies to the whole
session.

- Items 4, 6 to 14 → the deploy row in `docs/todo/desktop.md` (`[blocked:user]`, "rpi3-dns: deploy the labwc and Helium
  desktop (in tree) and prove it on the HDMI output, capped Helium included"); its text now lists them as steps. It is
  deliberately NOT HARVESTED into `TODO_LIST.md` while g.1 and g.2 are open: a pool agent must not deploy to the Pi and
  run a browser there unattended.
- Items 5, 20, 22 → the doc row (`[ready]`, queued in `TODO_LIST.md` and `docs/todo/desktop.md`), renamed today to
  "rpi3-dns: document the labwc desktop, the vc4 finding and the 2026-12-06 SD-card stall".
- Items 2 and 19 → the stall-exit row (`[ready]`, queued in `TODO_LIST.md` and `docs/todo/stability.md`), renamed today
  to "rpi3-dns: give the Pi a way out of a stall that only a power pull ends".
- Item 3 → the pre-existing queue row 787 ("rpi3-deploy.sh: on a failed switch print a triage block and keep one log
  per attempt").
- Items 1, 26, 28, 29 → owner questions (section g).
- Items 15 to 18, 24, 30, 32 → deliberately NOT HARVESTED as rows: they are verification steps that only exist after
  the deploy and are written into the deploy row, a decision that waits for the measurement of item 11, or cleanup.
- Items 23, 33 → owner decisions (hardware; ROADMAP), recorded here so a ROADMAP pass can pick them up.
- Items 21, 25, 27, 31 → AGENTS.md additions for my next session, the other Pi session's feature, a one-off check and a
  process rule; no row.

`scripts/check-todo-system.sh` after the edits: rc 0, "OK: TODO queue/library structure clean".

## Evidence and scratch

- Pi probes of this continuation: `~/.cache/rpi3-ui/probe16.sh` (state at 02:20:03: uptime 5506 s, boot `aaa5c444`,
  MemAvailable 216 MB, SwapFree 307 MB, `user-1000.slice` `infinity infinity`, dnsblockd RSS 344512 kB with
  `MemorySwapCurrent` 73662464) and `probe17.sh` (about 02:29: the two `crush -y` processes, `MemAvailable` 225120 kB,
  `SwapFree` 315812 kB, the logind sessions, the observer timer's `OnBootSec=90s` and `OnUnitActiveSec=60s`).
- Forensics of the hung boot: `~/.cache/rpi3-ui/probe13.out`, `probe14.out`, `probe15.out` (boot `f461d3b4…` ended
  2026-12-06 12:19:30; counts `oom` 0, `I/O error` 0).
- Earlier scratch of the session on evo-x2, `/home/lars/.cache/rpi3-ui/`: `probe1..15.sh`, `probe-tcp.sh`,
  `verify-desktop.sh` and `pi/verify-desktop.pi.sh`, `rescue.sh`, `rescue{,2,3}.log`, `build-test.log`,
  `copy-{small,helium}.log`, `build-toplevel.log`, `test-pkgs.nix`, `eval-slices.nix`, `labwc-man/`, `pi/shot-*.png`,
  `deploy-script/`, `fixture/` (with `mutation.nix`), `guard/` (`module.nix`, `expected-body.sh`; wrong design),
  `todo-gate.out`. The worktrees `wt` and `fixture-wt` are removed.
- On the Pi: `/home/lars/.cache/labwc-test/` and the test store paths `a4jhs14w…-labwc-0.20.2`, `0a2gvkkm…-grim-1.5.0`,
  `x0h86lx5…-mesa-demos`, `57v6jy30…-cage-0.3.1`, `cmjhf58q…-helium-0.22.6.1` (presence after the boot's `nix-gc` not
  checked).
- Built toplevel of the new desktop (worktree build of 2026-12-06):
  `/nix/store/a2j5i7pgky18461m92nrr6q6l5n4bpfs-nixos-system-rpi3-dns-sd-card-27.05.20261201.c555305`.
- Files edited in this continuation, committed by the daemon as `64cc8c988`: `TODO_LIST.md` (two rows renamed and
  re-premised), `docs/todo/desktop.md` (deploy row updated, doc row renamed), `docs/todo/stability.md` (stall-exit row
  renamed and rewritten), `docs/agents/desktop.md` (bullet 125 corrected), the 20-28 report (addendum).
- Earlier files of the session: `platforms/nixos/rpi3/desktop.nix` (`ce51202bf`), `docs/agents/desktop.md` bullets 123
  to 126 (`ad80c05d9`), `FEATURES.md` row 39 (`2e333d811`), `scripts/rpi3-deploy.sh` (`1676034f8`),
  `tests/test-dns-blocker-render.nix` (`40cc4fc75`), `CHANGELOG.md` line 9, `AGENTS.md` host row, the 05-08 report's
  harvest log.
