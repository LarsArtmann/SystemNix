# Television: the second browser (WebOS Chromium) trusts the dashboard through a store of its own, and the boot hook keeps that store and the browser's flags: proven in a VM and on the set; full status and self-review

## Scope

**What this report covers:** the session that made WebOS Chromium the working browser of the owner's television: evaluated on the owner's question of 2026-12-23 ("can we use it?"), installed that day, trusted on 2026-12-24, and its certificate store and flags file moved into the tree's boot hook with the watch reading them.

**Verified in this session, each by a command run in it (times CET):**

- Tree: `git rev-parse --short HEAD` printed `b259bd302` at 00:14 on 2026-12-24. The auto-commit daemon committed the change file by file, each commit one file of this session: `668d89040` (05:34), `3fd26e3ea` (05:48), `a00c6e1d4` (05:53), `4e3e37466` (06:11), `f608441e7` (06:14), `026ccab27` (06:16). This session made no commit of its own.
- The package: `nix build --no-link --print-out-paths .#television` built `/nix/store/4nh6zr1nlmbrx0r69s8digdyrnabcmb5-television-1.0.0` (the script under shellcheck, the hook parsed by BusyBox's `sh`, started under `run-parts`).
- The set, compared before anything was written (05:41): `television-apply --check` printed `ok browser2 ca`, `DIFF browser2 flags` (the file of 2026-12-23 named the same flags in another order) and `DIFF hook`.
- The set, applied from here (05:42:34, the way the watch applies): rc 0, 19 lines `ok`, 0 `DIFF`, the hook ran at 05:42:29 with the kernel up 42921 s, its log empty: `192.168.1.10 carries what the tree carries (apply)`.
- The VM: unit `tv-hook-vm-1`, started 06:00:53, rc 0 after 40 s; legs 10 to 15 each ended ("finished").
- The planted defect (the hook without its `chown`, in a detached worktree at HEAD with the change): unit `tv-hook-vm-3`, rc 1, leg 11 with `AssertionError: ['0:0', '0:0', '0:0']`. A first attempt (`tv-hook-vm-2`) was malformed (a dangling `if`) and was refused by the package's own parse check: that run says nothing about the test.
- Trust on the set: Caddy's access log of the site holds five requests of 192.168.1.10 at 04:18:58 on 2026-12-24, all 200 over HTTP/2, with the user agent Chrome 151 (the page, `app.js`, `app.css`, `font.ttf`, `mark.svg`); a screenshot over the browser's protocol at 04:24 showed the clock, the weather and both tables of the page.
- The cause, from the browser's own log (00:49:28, started with `--vmodule=nss_util=3`): "Initializing NSS without a persistent database." and "Neva certificates path is empty".
- The installer copy on the set (118272872 bytes) deleted at 08:47; the app partition reads 59 % used.
- The watch of the running generation (`journalctl -u television-hook.service`): it applied its own hook back at 05:49:14, read `carries what the tree carries (check)` at every run up to 08:59:12, and `the television does not answer (switched off, or its network is down)` at 09:09 and 09:19.

## a) FULLY DONE

1. **The browser is on the set and runs.** WebOS Chromium 1.1.38 (`io.github.sarahahzub.chromium`), installed on 2026-12-23 by hand, first start 22:25: the GPU probe passes (OpenGL ES 3.2, Mali Bifrost), the launcher picks the profile "medium", about 500 MB available at the start. The two risks named in the evaluation (GPU start, memory) did not occur on this set.
2. **It trusts the dashboard.** The browser opens no store of its home: its build carries webOS's database choice for Chromium, the system store alone, which the jail of an app does not show. The flag `--neva-certificates-path=<directory>` makes the same code open a second store, and the entry of `dnsblockd-CA` in it is trusted: the page loads over HTTPS (the five requests above).
3. **The hook keeps it so.** (Its place was widened at 13:23 on 2026-12-24, after the set had restarted: see the addendum.) `pkgs/television/50-systemnix` makes the store under the browser's data directory where it does not exist, adds or replaces the entry as for the first browser, gives the files to the owner of that directory (a step without effect on the set: its app partition reports the two database files as `root:root` with mode 777 after every run, read at 15:13; the browser, run as the app's user, reads them because of that mode), and writes `/tmp/io.github.sarahahzub.chromium/browser.flags` at every run with the flag and the parameter `browserFlags` of `pkgs/television.nix` (by default the loopback debugging port). Without the browser on the set it does nothing.
4. **The watch reads it.** `television-apply` has the facts `browser2 ca` (ok, no-browser as a note, no-database, missing, another certificate) and `browser2 flags` (the file against the line the hook writes; gone is a difference), and prints the installed version as `browser2 version` (read, not compared).
5. **Tests.** Six legs in `tests/test-television-hook-vm.nix` (10 to 15) run the real hook in the VM on the stand-in of the set: without the browser; the store made with the entry, the trust flags `C,,`, the owner and the flags line; a second start writing nothing into the store and the flags file back after its removal; a rotation; a certificate the hook cannot read; a lost store made again. The mutant without the `chown` fails leg 11.
6. **On the set, until the watch undid it.** The hook of the tree ran there at 05:42:29 and the comparison read equal afterwards. Seven minutes later the watch of the running generation, whose script knows neither new fact, found the hook different and applied its own back (05:49:14: the hook of generation 1085, fingerprint `71394ccb`), and every run since reads `carries what the tree carries (check)`. The set carries the new block from the next deploy on. The store that run made and the flags file it wrote stay, because that older hook touches neither: the store for good, the file until the set restarts.
7. **Docs.** `docs/services/lg-tv.md`: the section "WebOS Chromium, the second browser" (what it is, the jail, the flags, the trust with its cause, eyes and hands) and the Power paragraph (a magic packet wakes the set in eight seconds since 2026-12-23). `pkgs/television/README.md`, `docs/DOMAIN_LANGUAGE.md` (the terms WebOS Chromium and Browser flags; the table formatted), `FEATURES.md` (one row), `docs/services/television-dashboard.md` (the guard for Chrome 87 stays for LG's browser).

## b) PARTIALLY DONE

- **The browser managed by the tree:** its store and its flags are. Its package is not: the ipk was installed by hand, the tree does not pin it, and nothing installs it again after an app update or a reset. The watch reads the version and compares nothing.
- **Eyes on the set:** a screenshot and a page's text work through the debugging port (loopback of the set, reached over a forwarding whose host key was proved first), with scripts of this session under `~/.cache/tv-helium/` that are not in the tree.
- **The top-ten list the owner asked for (2026-12-23):** items 1 (the browser), 2 (trust and start flags from the tree) and 3 (eyes) are done in part; the start page is not managed (the profile protects it with a hash), and items 4 to 10 are not started.

## c) NOT STARTED

- Wake and open by one command from evo-x2 (the magic packet is proven; nothing sends it on a command of the tree).
- De-LG: what the set resolves through dnsblockd, and ad and telemetry names blocked.
- The Magic Remote as pointer and keyboard for evo-x2; the dashboard's further channels; building the browser with Helium's patches; a home screen; the screensaver question of the decision row.
- A real boot of the set with the new hook: the flags file lives in `/tmp`, the hook at boot writes it, and no boot has happened since (the kernel was up 42921 s at 05:42). If it did not, the watch would print `DIFF browser2 flags` within ten minutes and apply.

## d) TOTALLY FUCKED UP

- **A line cut by `cut -c1-260` was read as a whole.** "The browser holds no certificate database open" was read from the first 260 characters of a line that listed more files; an hour went into hypotheses before the uncut read (00:44:18) showed the same five files and none of the store.
- **Reasoned from source that was not the binary's.** The store was put under the browser's `$HOME/.pki/nssdb` after reading Chromium 151 upstream, and then checked for format, ownership and jail for hours; the binary carries webOS's own `nss_util.cc` (its log names a "Neva certificates path"), and its verbose log ended the question in one start (00:49).
- **Two samplers for the set failed on its BusyBox** (`sleep 0.05` is invalid there; `$((SECONDS + 14))` gave "unknown operand"): a script for the set is read against BusyBox's shell before it runs there.
- **The set's screen was taken at night.** The browser was launched at 03:42 and 04:18 while the set showed its HDMI 2 input and the house read the owner as asleep; the input was asked for again at 08:47 (the set showed its screensaver then).
- **Three magic packets (21:25, 21:45, 22:15 on 2026-12-23) turned the set's screen on**, each said in the session when it happened.
- **The first planted defect was malformed:** a deleted line left a dangling `if`, and the run proved the package's parse check instead of the test. The second was made well.

## e) WHAT WE SHOULD IMPROVE

- Pin the browser's package in the tree and let the hook watch install or update it, with the version a difference (row below).
- Bring the reader of the debugging port into the tree: the forwarding with the host-key proof, a screenshot and a page's text (row below).
- Before a session launches anything on the set: read the foreground app and the house's sleep state, and restore the input afterwards.
- When the flags change while the browser runs, the hook does not restart it (it would interrupt what is shown); a start reads them.

## f) Things to get done next

Each landed in `TODO_LIST.md` and [desktop.md](../todo/desktop.md).

1. Pin the ipk of WebOS Chromium by hash, let the watch install or update it, and make the version a difference.
2. Bring the reader of the debugging port into the tree as a command.
3. One command from evo-x2 that wakes the set and opens the dashboard in the second browser.
4. The decision row of the browser and home screen is updated: the Chromium part is decided and done; the home screen and the screensaver are open.
5. The deploy leg of the hook row is ticked: the deploy of 2026-12-23 18:45 carried it, and the watch applied it at 21:28.

## g) Questions I can not answer myself

1. Shall the debugging port stay on by default (the parameter `browserFlags`)? It answers on the loopback of the set alone, and nothing reaches it but the root shell the tree owns.
2. Shall the dashboard be what the second browser opens at every wake, and what shall send that: the tile "Turn on TV", the wake-up of the house, the remote?
3. The browser exited by itself 149 seconds after the launch of 03:42 (status 0), while the set showed another input before: what closes it?
4. The set answered about fourteen minutes after two of the three wakes of 2026-12-23 and was silent then until the next packet, and through the night after the third: what turns its network off?

## Addendum (2026-12-24, 13:23 to 14:06): the flags file moved into the app's directory

- Read at 13:19: the set had restarted (the kernel up 11126 s at 13:23, the boot at about 10:17; the hook ran at that boot when the kernel was 37 s old) and `--check` printed `DIFF browser2 flags: the flags file is gone (it lives in /tmp, empty at every boot)`. The hook of that boot was the older one of the running generation on evo-x2, so the second browser would have started without its store until a deploy.
- The launcher reads two files (`bin/run.sh`, line 83): `browser.flags` in the app's directory and the one in `/tmp`. At 13:23 the line was written by hand into the app's directory (root:root, 644, 181 bytes) and copied to `/tmp`: the next start of the browser reads the flag again, without a deploy.
- In tree since then: the hook writes both files at every run; the watch reads the one in the app's directory (gone after an update of the app until the next run). The package built (`/nix/store/9rxlpm4pp2jr06fz0qnd0di93rbz8v64-television-1.0.0`) and the hook was applied to the set by hand at 14:06:03: 19 lines `ok`, 0 `DIFF`, its log empty, both files on the set `644 root:root 181 bytes` with the same line. The VM test: unit `tv-hook-vm-4` ended rc 1 in leg 11 with `chmod: command not found` in the hook's log, a defect of the stand-in and not of the hook (the set's BusyBox has `chmod`, as the clean run on the set shows; the test links every tool the hook names into the PATH of the set, and `chmod` was new); with `chmod` linked, unit `tv-hook-vm-5` ended rc 0 after 40 s with legs 10 to 15 (two assertions added: the mode and owner of the file in the app's directory, and the copy in `/tmp`). A planted defect in a detached worktree (the hook without its `cp` into `/tmp`) ended rc 1 in unit `tv-hook-vm-6`, at the assertion of that copy.
- The watch of the running generation put its own hook back again afterwards, as before: the two files stay.

## Self-review

- Every number above was read in this session by a command: the store paths, the five requests, the hook's run time, the two VM runs with their exit codes and the assertion text, the bytes of the deleted installer.
- "Trusts" is proven by the requests in Caddy's log and the screenshot, not by the browser's own words; the cause is proven by the browser's log under verbose logging, and the code that prints those lines was read in LG's Chromium (the line "Neva certificates path is empty" is in webosose's `nss_util.cc` and in no upstream one); the project's build was not read for that file.
- The hand apply of 05:42 held seven minutes: the watch compares with the script and the hook of the running generation and put that hook back at 05:49, as it must; what is on the set from this session is the browser, its store and (until a restart) the flags file, and nothing else until a deploy.
- Not proven: the new block at a boot of the set; that an app update keeps the data directory (the hook makes the store again if it does not); that the watch's unit reads the three facts live (it compares with the script of the running generation, so from the next deploy; the hand apply of 05:42 used the script built from the tree at that moment).
- The daemon's six commits were not rewritten: each holds one file of this session and nothing of another.
- The formatter ran on `FEATURES.md` and `docs/DOMAIN_LANGUAGE.md` after a run on copies showed that no word changed (the two differing "words" in the glossary were the table's separator rows); the glossary failed `dprint check` at HEAD before this session touched it.
