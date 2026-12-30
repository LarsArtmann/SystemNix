# The Television (LG 65UP75003LF, rooted)

**Hardware:** LG 65UP75003LF (65", webOS 6.5.3, firmware 03.53.45), the second display of the desk on evo-x2's `DP-2` (the first is the 31.5" monitor of [display-telemetry.md](display-telemetry.md))
**Address:** `television.home.lan` = `hostRecords.television` (`platforms/common/dns-local.nix`), 192.168.1.10, on the Wi-Fi (owner ruling 2026-12-18); MAC `dc:03:98:77:85:f8`
**Root access:** the Homebrew Channel (rooted 2026-12-18); SSH on port 22 with the key of evo-x2 only
**In the tree:** `pkgs/television/` (the boot hook, the dnsblockd certificate, the host key fingerprint, the `hwid` CLI built for the set, the apply script; `nix run .#television`), `modules/nixos/services/television-hook.nix` (the comparison with the running generation on a timer) and `modules/nixos/services/home-assistant-television.nix` (the pairing step)

`tv.home.lan` is **not** the television: it is the dashboard this host serves for it ([television-dashboard.md](television-dashboard.md)).

## What SystemNix does with it

| Piece                        | Where on the television or this host                                                  | What it is                                                                                                                                                      |
| ---------------------------- | ------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| The boot hook `50-systemnix` | `/var/lib/webosbrew/init.d/50-systemnix`                                              | DNS to dnsblockd only, the telnet shell limited to evo-x2, SSH with the key only, the authority of dnsblockd in the database of the set's browser, a boot stamp |
| `dnsblockd-ca.pem`           | `/var/lib/webosbrew/systemnix/dnsblockd-ca.pem`                                       | The certificate authority of dnsblockd on evo-x2 (the dashboard and the block page answer HTTPS with certificates minted from it)                               |
| `hwid`                       | `/var/lib/webosbrew/systemnix/hwid`                                                   | The `hwid` CLI of hardware-identity, built statically for armv7l; the hook watch runs it on the set and prints the set's fingerprint                            |
| `authorized_keys`            | `/home/root/.ssh/authorized_keys`                                                     | Exactly the keys `television-apply` names (default: the public half of `~/.ssh/id_ed25519`); the hook starts `dropbear` with the key file there                 |
| The update block             | the marker `/var/luna/preferences/webosbrew_block_updates`                            | LG's firmware updates stay off: an update can remove root                                                                                                       |
| The pairing record           | the television's pairing store, kind `com.webos.secondscreen.gateway.clientprofile:1` | One record for Home Assistant, `vendorId systemnix`, made by the pairing step over SSH (LG's own records stay untouched)                                        |
| The pairing step             | `home-assistant-television-pair.service` (+ timer, every 10 min)                      | Pairs the television with Home Assistant without a prompt on the screen and seeds its config entry                                                              |
| The hook watch               | `television-hook.service` (+ timer, every 10 min) on evo-x2, under a user of its own  | The set compared with the running generation; a difference is applied from evo-x2, a set that does not answer is left alone                                     |

The television runs no Nix: the files it needs live in this tree and are put there by one script.

## Root access and how it is kept narrow

The Homebrew Channel starts, at every boot, a root shell on telnet (port 23) and an SSH daemon that also takes passwords. Its startup script ends with `run-parts /var/lib/webosbrew/init.d`, and that is what runs the hook SystemNix carries (`pkgs/television/50-systemnix`): in a process with no environment (the Channel spawns its script with three variables and no `PATH`), which is why the hook sets its own `PATH`. It narrows both doors:

- **Telnet (port 23)** answers evo-x2 only (`iptables`, source 192.168.1.150). It is the fallback door for the day SSH fails; `touch /var/luna/preferences/webosbrew_telnet_disabled` on the television ends it from the next boot on. Whether to close it for good is an open decision (todo `docs/todo/desktop.md`).
- **SSH (port 22)** takes the key only: the hook replaces a daemon that is not running, or one that takes passwords, by `dropbear -R -s -p 22`, detached.
- **The television proves its identity** before anything is sent to it: `television-apply` and the pairing step compare the host key it presents with `pkgs/television/host-key.sha256` and refuse on a difference (a device that takes the television's address cannot be handed the key).
- **DNS** leaves the television for dnsblockd only (every other destination on port 53 and DNS over TLS is refused). The certificate authority of dnsblockd is a separate matter: the browser of the set decides through its own database ([The certificate of the dashboard](#the-certificate-of-the-dashboard)).

Developer mode: the Homebrew Channel needs LG's developer mode, which runs out (about 50 hours after it is switched on). Whether root survives that limit is an open watch (todo `docs/todo/desktop.md`, "does root survive the developer-mode limit").

## Apply the files

```sh
nix run .#television             # put the files there, run the hook, read each of them back
nix run .#television -- --check  # compare only: write nothing, exit 1 on any difference
```

`television-apply` proves the host key, writes the hook, the certificate and the key file, asks the Homebrew Channel to keep the updates blocked, starts the hook through the set's own `run-parts` (the way the boot starts it) and compares what it reads with the tree. It needs no root on this host (it uses the owner's SSH key). Details and the undo: [pkgs/television/README.md](../../pkgs/television/README.md).

Among the lines it prints is the proof of the boot, `ran this boot`: `/tmp` of the set is empty at every boot, the hook writes the age of the kernel there when it runs, and the script reads that file back. `at boot, 40 s after the kernel started` is a boot that worked; `the hook did not run since the kernel started` is the state of 2026-12-18 to 12-21 (below). The wall clock proves nothing there: the set booted two and a half hours behind on 2026-12-20, and at its boot of 2026-12-22 20:51 its clock began at `2021-01-01 01:00`, read `2026-12-21 18:20` when the hook ran 36 s later (26 hours behind) and stood right within its first minutes. So the date in the `note last run` line is what the clock of the set read at that run, never the date of the boot; since 2026-12-22 the line says so (in tree, live from the next deploy). Each run also leaves one line in `/var/lib/webosbrew/systemnix/hook.log` on the set.

```sh
nix run .#television -- --check | grep -E 'ran this boot|shebang|last run'
```

**What proves the script (since 2026-12-26).** Legs 20 to 24 of [tests/test-television-hook-vm.nix](../../tests/test-television-hook-vm.nix) run it over ssh against a stand-in of the set in a virtual machine: the compare names what is stale and writes nothing (exit 1), the apply puts the files there, trims a key given by hand, asks for the blocked updates, starts the hook the way the boot does and reads every fact `ok`, after it the compare is quiet and a second apply changes nothing; a set that is off is named as such and nothing is written; an apply that fails halfway names the step and writes nothing past it, and one whose hook does not run is not read as done. The legs found that a write which could not land ended the script on an exit code with no word of its own: since, the script names the session that did not end well and the words it sent, and a set it cannot read is named as that instead of twenty facts reading as missing. The script pins the host key of the real set, so the stand-in's ssh server presents a key made for the test and the legs run a second build of the package whose pin is that key. The stand-in is a system of this tree with the set's BusyBox tools linked where the set keeps them and every session forced through the PATH of the set: it stands for the script's sessions, not for the set's own ssh server, its real service client or its browser. Before these legs the only proofs were the applies on the set.

## Kept true from evo-x2

`services.television-hook` (on evo-x2) runs the same comparison every ten minutes (`television-hook.service`, started by `television-hook.timer`). The unit needs nothing of this host but the owner's key: it runs under a user that exists for the length of the run, and PID 1 hands it the two halves of the key as its credentials (`LoadCredential`) before it starts; the unit never reads under `/home`.

- a set that carries what the running generation carries passes;
- one that differs gets the files of the generation applied from here, then is compared again;
- one that does not answer (switched off, or its network down) is left alone and the unit passes: nothing reaches a shell of a set that is off, and the next look finds it.

So the set follows the deployed generation without a person: a changed hook is on the set within ten minutes of the deploy, and a hook that failed at a boot is applied ten minutes later at most. The same happens to a version put on the set by hand from a tree that is not deployed: on 2026-12-23 a hook of another version was applied at 01:56, and the run of 01:58 wrote the files of the generation over it, started the hook there and compared again. To try a version that is not deployed on the set, stop `television-hook.timer` first and start it after. A run whose apply fails fails the unit (the usual alert route). Read it:

```sh
systemctl list-timers television-hook.timer
journalctl -u television-hook.service -n 20 --no-pager
```

Two alerts cover it, one for each way it can go wrong. A run that fails takes the route every unit has (the failure toast, and SigNoz's failed-units rule). A run that does not come leaves no failure anywhere: a timer that is not running, or a unit stuck in its start, fails nothing. For that, SigNoz's rule `Television Hook Watch Stale (>30min without a run)` reads the age of the timer's last trigger (node_exporter's systemd collector exports `node_systemd_timer_last_trigger_seconds`; three of the ten-minute interval) and alerts when it is older than 30 minutes, or when the stamp is missing 30 minutes after a boot. A set that does not answer does not trip it: that run passes and its timer keeps firing. The rule is live since generation 1088: the provisioning of that generation at 01:55 on 2026-12-26 put it in SigNoz, and the run of generation 1089 at 06:33 read it as unchanged among 86 rules.

A run ends in one of three lines: `the television carries what this generation carries`, `the television does not answer (switched off, or its network is down): nothing to compare`, or `the television differs from this generation, applying it:` followed by the script's own lines. It must never print `cannot read the key`. That is the defect of the unit's first shape (live as generation 1079, from 2026-12-21 10:49): it ran as root without capabilities and read the key under `/home` itself, and root without `CAP_DAC_OVERRIDE` cannot open a `0600` file of another user, so each of its 123 runs failed, the failure route firing on every run and the health checker printing `FAILED:` lines from 11:45 on, until the timer was stopped by hand on 2026-12-22 at 07:21; a generation built from a tree frozen before the reshape started it three more times from 17:38 to 17:58, until a second stop at 18:04. No evaluation of the unit shows what the unit can read; systemd starting it is the proof, and `tests/test-television-hook-vm.nix` is that start (`tests/test-television-hook.nix` reads the shape and runs the script by hand). The unit got its user and its credentials in the tree on 2026-12-22 (`d4b9ef0fb`) and is live since generation 1081, switched at 22:18 that day: its first run at 22:18:00 reached the set and found every fact equal, its second at 22:28:00 the same. A real boot is on record: the set booted at 20:51:01 that day and the hook ran 36 s after the kernel started, which the unit's first run read back (`ran this boot at boot, 37 s after the kernel started`). While its timer is stopped, `nix run .#television` by hand is the watch.

The script that failed at every boot from 2026-12-18 to 2026-12-21, and what found it: the build had rewritten the hook's shebang into a store path (the fixup phase of the stdenv patches every shebang under `$out`), which does not exist on the set, so its `run-parts` answered `can't execute ... No such file or directory` into `/dev/null` at every boot while every run by hand went through `sh <file>` and passed. The build now refuses a hook whose first line is not `#!/bin/sh` or that names a store path, and starts it under BusyBox's `run-parts` in an empty environment before it leaves the builder (live since generation 1079, switched 2026-12-21 10:49).

## The fingerprint of the set (`hwid`)

The `hwid` CLI of hardware-identity is on every computer of the fleet (owner, 2026-12-19), and since 2026-12-29 on the television: it prints the fingerprint of the machine it runs on, a hash over what the hardware says of itself. The set runs no Nix and its glibc (2.28) is older than any binary of the store, so the tool arrives as one file, statically linked against musl for armv7l: the `hwid-armv7l-static` package of the hardware-identity flake (`nix build .#hwid-armv7l-static` there, on the Linux build systems alone), which `pkgs/television.nix` takes as `hwidArmv7lStatic`. The three call sites name it, the package, the app and the module of the hook watch, so the store path is one; `tests/test-hardware-identity-config.nix` reads that the television package of the flake carries it.

`television-apply` puts it at `/var/lib/webosbrew/systemnix/hwid` (mode 755) beside the certificate, reads it back by its hash as the fact `hwid` (`ok hwid`, or a `DIFF` that the next apply replaces), and on the set alone runs it: `note hwid the set says fingerprint: <hex>`. A stand-in of another architecture receives the file and is not asked to run it (`not run: the set is x86_64 and the tool is built for armv7l`); a set that is an ARM machine and cannot start the tool is a `DIFF` with the kernel's words for it. The build refuses a file that is not an ELF of a 32-bit ARM machine (bytes 18 and 19 of its header), so a package of another platform is named before it reaches the set. Legs 25 and 26 of `tests/test-television-hook-vm.nix` run the path against the stand-in with a file of the tool's shape; the tool's own run is read on the set.

Read it on the set:

```sh
ssh root@television.home.lan /var/lib/webosbrew/systemnix/hwid
journalctl -u television-hook.service -n 5 --no-pager | grep hwid   # the line of the last run of the watch
```

The fingerprint is a note, not a pin: nothing compares it with a value in the tree (the set is proven by its SSH host key, `pkgs/television/host-key.sha256`). A tree that carries no hwid (a lock whose hardware-identity input is older than the output) leaves the file of the set alone and names it as a note: the script replaces and never removes.

**Read on the set (2026-12-30 01:47).** The static binary (1,215,308 bytes, an ELF of a 32-bit ARM machine with no interpreter and no dynamic section; sha256 `2a0cd11a…`, the build of the tree's nixpkgs, put there by hand in the form the apply writes so that the first generation that carries it finds it equal; a build under another nixpkgs, `25815835…`, ran there too) ran as root: `fingerprint: b282420d19431298d1f61b4c5a82cfbe`, the same line from both builds, four times in all. Its twelve sources: the eMMC serial (`0x7900c05e`), the Wi-Fi address of `wlan0`, the machine-id of the set's dbus (`/etc/machine-id` is empty there; the collector takes the first non-empty file), the model and the two `compatible` lines of the SoC, the CPU, the input and NIC inventories, `wifi_phy`, 1 GB of RAM and 7 GB of disk. The tree carries none until the input floats, so until the first deploy of a lock with `hwid-armv7l-static` the file is the hand-installed one: a generation built from this tree names it as its note (`the tree carries none; the set keeps its file`), and the generations before this change neither read nor touch it.

## The certificate of the dashboard

The dashboard ([television-dashboard.md](television-dashboard.md)) and the block page of dnsblockd answer HTTPS with a certificate minted from the authority `dnsblockd-CA` (`pkgs/television/dnsblockd-ca.pem`). The browser of the set (`com.webos.app.browser`, an engine that reports Chrome 87) decides through NSS and opens two databases for it: the system's, `/etc/pki/nssdb`, which lies on the read-only image of the set, and its own, `/mnt/lg/cache/webbrowser/chrome/nssdb`, which it unpacks from a tarball of its package and unpacks again when the version of that tarball changes. It reads no copy of the system store: from 2026-12-18 to 2026-12-22 the hook mounted a copy of `/etc/ssl/certs` with the authority over that folder (the jail of the browser carried the mount too), `television-apply` read `store mounted`, and the browser refused the page from its first start on 2026-12-22 21:13 on.

Since 2026-12-23 the hook puts the authority into the browser's own database at every run, with `certutil -A -d sql:/mnt/lg/cache/webbrowser/chrome/nssdb -n dnsblockd-CA -t C,, -i <the certificate>`: written only when the entry is missing or is another certificate (a rotation), nothing done on a certificate the hook cannot read, and the files stay the browser's (uid 6429, gid 5000, read from the directory). The copy of the system store is no longer mounted, and the hook removes the one an earlier run left. This hook is in the tree since 2026-12-23 01:44 and on the set from the first deploy of evo-x2 after that: until then the watch of the older generation keeps the hook of the overlay on the set, and the entry made on 2026-12-23 stays (that hook does not touch the database).

Proven on the set (2026-12-22 and 23; the measure is what reached Caddy's access log for the site, after a fresh start of the browser each time):

- with the entry in the database the browser fetched the page and its four files four to seven seconds after its start (22:58:03, 01:34:32 and 01:58:11);
- with the entry removed by hand it fetched nothing (01:28:33, read for 35 seconds);
- the hook of the tree restored the entry after a removal by hand (`nix run .#television` at 01:56:26, `ok browser ca`).

Not shown: whether a browser that is open reads a new entry without a start (the launch call on the open one loaded nothing at 01:31:51), and how the page came through on 2026-12-21 at 01:23, when the authority was in neither database of the set.

Read it: `nix run .#television -- --check | grep 'browser ca'`, and on the set after a start of the browser `certutil -L -d sql:/mnt/lg/cache/webbrowser/chrome/nssdb | grep dnsblockd-CA`. A browser that shows the error page is closed and opened again once the entry is there (on a terminal, since `luna-send` prints only there):

```sh
/usr/bin/luna-send -i -n 1 luna://com.webos.applicationManager/closeByAppId '{"id":"com.webos.app.browser"}'
/usr/bin/luna-send -i -n 1 luna://com.webos.applicationManager/launch '{"id":"com.webos.app.browser","params":{"target":"https://tv.home.lan"}}'
```

Then read from evo-x2 that the page was asked for ([television-dashboard.md](television-dashboard.md), "Show it on the set").

## WebOS Chromium, the second browser

The set has a browser that is not LG's: WebOS Chromium ([sarahahzub/WebOS-Chromium](https://github.com/sarahahzub/WebOS-Chromium), BSD-3, a Chromium built for webOS televisions; the one installed reports Chrome 151), app id `io.github.sarahahzub.chromium`. The owner chose it on 2026-12-23 ("it's my TV, so it should be my software"). It was installed by hand that day and started at 22:25 as version 1.1.38 (`luna://com.webos.appInstallService/dev/install` with `{"id":"systemnix","ipkUrl":"/media/developer/systemnix-chromium.ipk","subscribe":true}`: `ipkUrl` is a plain path, the last reply is status 30). Since 2026-12-25 the tree pins its package: `browserVersion` of `pkgs/television.nix` (1.1.39) fetches the release file by its hash, and the watch installs it when the set names another version (`television-apply` copies the file to the set, checks its hash there and hands it to the install service of the set through `pkgs/television/install-browser.sh`; the fact is `browser2 version`). An update replaces the directory of the app, so the hook runs right after it and makes the store and the flags again, and a browser that ran before the update is asked for the dashboard again. The first real update (1.1.38 to 1.1.39) is the first deploy that carries it, and none landed on 2026-12-25 (the entry gate refused every attempt); its outcome goes into the status report of the day it lands, until then the set runs 1.1.38. Its project documents what it lacks: no sandbox, no Widevine, no sync, no file dialog, and a New Tab page that talks to Google unless the search engine is changed. Nothing is logged into it that matters.

What it showed on this set (webOS 6.5.3, 1.3 GB): the GPU probe passes (OpenGL ES 3.2, Mali Bifrost) and the launcher picks the profile "medium" with about 500 MB available at the start. It runs as uid 6650, gid 5000, in the jail `/var/palm/jail/io.github.sarahahzub.chromium`, which shows it `/media/developer`, `/tmp`, `/usr` and three folders of `/etc` (fonts, prefs, ssl) with a few files of it, and nothing else of `/etc`: a file under `/etc/chromium/policies` would never reach it.

**Flags.** The launcher (`bin/run.sh`) reads `browser.flags` at every start, one flag per line, from two places: the app's directory (`/media/developer/apps/usr/palm/applications/io.github.sarahahzub.chromium/browser.flags`, which lasts over a restart of the set and is replaced by an update of the app) and `/tmp/io.github.sarahahzub.chromium/browser.flags` (empty at every boot). Since 2026-12-24 the hook writes it at every run with one line: `--neva-certificates-path=<its store>` (below) and the flags of the parameter `browserFlags` of `pkgs/television.nix`, by default `--remote-debugging-port=9222 --remote-debugging-address=127.0.0.1`. The watch reads it as the fact `browser2 flags`. A browser that is running reads a changed file at its next start only. The launcher also reads a file of that name from `/tmp/io.github.sarahahzub.chromium/`, and since 2026-12-25 the hook writes none there: that directory is the launcher's, which makes it as the user of the app, and the copy the hook wrote on 2026-12-24 (because the set had restarted that morning while the older hook was running and `/tmp` had come back empty) made the directory root's. So every start after the next boot ended at the first line of the launcher (`status 256 after 0 s` in `data/early-exit.log`, no `browser.log`): four launches between 05:28 and 05:43 on 2026-12-25 were answered with `returnValue: true` and none started the browser. After the directory was given to 6650:5000 (05:54) one launch showed no browser process twelve seconds later (cause not established), and the one at 05:56 showed the dashboard, read at 06:02. The VM test reads that the hook leaves `/tmp` to the launcher.

**Trust.** This browser opens no certificate store of its own. Its build carries webOS's choice of database for Chromium (the code of LG's own engine): the system database alone, `/etc/pki/nssdb`, which the read-only image holds and the jail does not show; so it starts "without a persistent database", reads a store under `$HOME/.pki/nssdb` not at all, and refuses the dashboard with `net::ERR_CERT_AUTHORITY_INVALID` (read on 2026-12-24 from its log under `--vmodule=nss_util=3`, after a store under its home directory had held the authority since the day before and the browser's certificate page said "No certificates"). The same code opens a second store where the flag `--neva-certificates-path` names a directory, so the hook keeps the authority in `/media/developer/apps/usr/palm/applications/io.github.sarahahzub.chromium/data/.pki/nssdb` (made with `certutil -N --empty-password` where it does not exist, the entry added or replaced as for the first browser, the files given to the owner of that data directory, 6650:5000; on the set the app partition reports the two database files as `root:root` with mode 777 after that too, read on 2026-12-24 at 15:13, and the browser, run as the app's user, reads them because of that mode), and names that store in the flags file. Proven on the set on 2026-12-24 at 04:18:58: started with the flag, the browser fetched the page and its four files from Caddy over HTTP/2, all 200, with the user agent Chrome 151, and the screenshot of the page showed the clock, the weather and both tables.

Read it: `nix run .#television -- --check` prints `browser2 ca`, `browser2 flags` and `browser2 version`.

**Eyes and hands.** The debugging port answers on the loopback of the set alone. `nix run .#television-open -- --no-wake --no-open --text` prints the text of the page the browser shows, and the same command with `--shot <file.jpg>` writes a picture of it (it proves the host key as `television-apply` does, forwards `127.0.0.1:9222` of the set to a loopback port of evo-x2 for the run alone, and asks the browser's protocol; without `--no-open` it opens the dashboard first; read on the set on 2026-12-25: the text and a 105 KB picture, and the forwarding gone afterwards). By hand the same steps are: compare the fingerprint with `pkgs/television/host-key.sha256`, forward the port, and the browser's protocol gives the list of pages (`/json/list`), a page's text and a screenshot of what the set shows (`Page.captureScreenshot` over the websocket; the headless mode is not built, and `/dev/fb0` reads nothing). The commands of the session are not in the tree (row in [desktop.md](../todo/desktop.md)). A launch always starts a new browser process: `closeByAppId`, then `launch` with `{"id":"io.github.sarahahzub.chromium","params":{"target":"https://tv.home.lan"}}`. On this set the service `system.launcher` does not exist (`Service does not exist: system.launcher`, 2026-12-25): the call that opens the browser with a page is `com.webos.applicationManager/launch` with the id and the page in its params. `nix run .#television-open` wakes the set and opens a page that way over SSH, with the host key proved first (`--host`, `--target`, `--timeout`, `--no-wake`; the hardware address and the page come from `platforms/common/television-facts.nix`).

## The pairing step (Home Assistant without a prompt)

Home Assistant's LG webOS integration pairs through a flow that shows a prompt on the television's screen, and it needs a person with the remote every time the instance is built again. The module does the same through root:

1. Before every start of Home Assistant (outside its sandbox, as root) and every 10 minutes (`home-assistant-television-pair.timer`), the step proves the television's host key.
2. It makes a client key (`/var/lib/hass/television/client_key`, kept with the config directory) and, while the television has no pairing record for it, writes the record into the television's pairing store over SSH as the service that owns that store, then keeps a receipt (`registered_key`).
3. It reads the television's device id once (`device_uuid`, from the websocket hello on port 3000) and seeds the config entry into Home Assistant's config-entry store: added once, then carrying the key and the device id (the entry's unique ID).
4. When the entry changed, Home Assistant is stopped for the write and started after it (once).

A television that is off holds nothing up: the step changes nothing in the store, and the next look pairs it.

```sh
systemctl list-timers home-assistant-television-pair.timer
journalctl -u home-assistant-television-pair.service -n 20 --no-pager
python3 - <<'PY'
import json
for entity in json.load(open("/var/lib/hass/.storage/core.entity_registry"))["data"]["entities"]:
    if entity.get("platform") == "webostv" and not entity.get("disabled_by"):
        print(entity["entity_id"], entity["unique_id"])
PY
```

The last command needs root (`/var/lib/hass` is the service's): it prints `media_player.television` and the device id.

### Start over (`--forget`)

For a key that left this machine (a session printed it, a backup leaked): the step deletes the record of the current key on the television, makes a new key and pairs again, with Home Assistant stopped from the deletion to the write. Run it by hand as root, with the arguments of the unit (`systemctl cat home-assistant-television-pair.service` names them):

```sh
sudo systemctl start home-assistant-television-pair.service   # a plain look, pairs what is missing
```

For `--forget`, run the step with the unit's arguments plus `--forget --around-service home-assistant.service` (the unit of the timer does not pass `--forget`; the start of Home Assistant runs the step without it). This was last needed on 2026-12-19, when a session printed the key of the first pairing into its output; the key was rotated the same day.

## Power

The television wakes with its remote or with LG's "Turn on via Wi-Fi" (magic packet; off by default). Since 2026-12-23 a magic packet from evo-x2 wakes it: one to `dc:03:98:77:85:f8` on ports 9 and 7, sent to `192.168.1.255` and `255.255.255.255`, was answered eight seconds later (21:25, 21:45 and 22:15 that day), so the setting is on now. Twice the set answered for about fourteen minutes after such a wake and was silent again until the next packet (21:25 to 21:39, 21:45 to 22:00), and after the third (22:15) it answered through the night: what turns a set off after a wake was not established (no automation of this tree does; the kernel did not restart). A set that is off answers nothing until it is woken. The earlier reading stays for the record: on 2026-12-19 17:28 the packet gave no answer while the set was off, the setting being off then. evo-x2 sees the set on `DP-2`; `sensor.tv_state` and `sensor.tv_hours_showing_today` in Home Assistant come from the kernel's view of that link ([display-telemetry.md](display-telemetry.md)). `nix run .#television-open` offers four packets through `wol` (two addresses, ports 9 and 7): the two to the broadcast address of the LAN are sent on evo-x2 and the two to `255.255.255.255` are refused there, and the command says how many went (bash cannot send one itself: a datagram to a broadcast address needs a socket that may broadcast). The set answered six seconds after a wake from standby on 2026-12-25, and a run with the set already on ended after eleven seconds with the dashboard on the screen (09:53). Two more open the dashboard after a wake, in the tree since 2026-12-25 and live from the first deploy that carries it (the tile's step was read as an evaluation, not pressed): the tile "Turn on TV" of the Overview (`script.turn_on_television` asks the set's application manager for the browser with the page fourteen seconds after its packets, with the integration's own key; a step that fails ends the tile well) and `television-open`. The hook asks for the dashboard itself at the first run after a boot, twenty seconds on and again while no launcher of the browser is to be found (three asks at the most), so the set shows the dashboard where LG's home screen would be; a wake from standby is no boot and asks nothing (the tile and the command are for that).

## Traps

- **The pairing step needs capabilities the tree's `harden` takes away.** Root reads the owner's SSH key under `/home` and hands its files to Home Assistant's user inside that user's directory: `chown` needs `CAP_CHOWN`, the write there `CAP_DAC_OVERRIDE`, the mode bits of a file root does not own `CAP_FOWNER`. The search capability alone failed every run of the timer's unit at the `chown` with EPERM (16 runs on 2026-12-19, generation 1071), and no build sandbox sees a dropped capability: only the live unit does. The unit carries the four capabilities since commit `5abe33673`.
- **The media player's id follows the entry's unique ID.** An entry without the device id gives `media_player.unnamed_device` (and a `webostv` warning "without a unique ID" at every start); with it, `media_player.television`. The step reads the id over the websocket hello of port 3000: a set that is off when the entry is seeded gets its id at the next look (and one restart of Home Assistant).
- **The device registry keeps what the first start made.** The device of the entry carries both identifiers (`webostv` with the device id, and `webostv` with none), and the entity row `switch.television_screen` (`unique_id` `None_screen`, disabled by the integration) stays from the time before the id; both are harmless.
- **A key that was printed is burned.** The client key is a secret like any other: never `cat` the key file or the config entry into a session's output; read the entity id (above) or the receipt instead.
- **`tv.home.lan` is this host.** The television is `television.home.lan` (192.168.1.10); ports 3000, 3001 and 8080 on `tv.home.lan` are evo-x2's services ([display-telemetry.md](display-telemetry.md), "What was learned").
- **`--forget` against a television that does not answer forgets nothing**: the key stays and the step says so; run it again when the set is on.
- **The Homebrew Channel's daemon takes passwords until the hook runs.** From its start until the hook has replaced it, port 22 takes a password: about forty seconds at a boot where the hook works, and until the next look of the hook watch where it does not.
- **A shebang that names the store does not exist on the set.** The stdenv's fixup phase rewrites every shebang under `$out` into a store path, and the set's kernel answers `No such file or directory` at the exec: silent at a boot (the runner's error goes to `/dev/null`), and invisible to a run through `sh <file>` or to `sh -n`. The package restores the line, asserts it after the fixup phase and starts the hook under BusyBox's `run-parts` in an empty environment (the boot's conditions) in the build.
- **Root without capabilities is no reader of another user's file.** The tree's `harden` empties the capability set of a unit, and a unit with no `User=` runs as such a root: `-r` on the `0600` key of the owner is false, and no build sandbox and no evaluation of the unit shows it (the pairing step met the same wall at its `chown`, above). The hook watch failed 127 runs that way under two generations, from 2026-12-21 10:49 to 2026-12-22 17:58. A unit that needs a file gets it as a credential (`LoadCredential`: PID 1 reads it, the unit runs under a user of its own), and its first start belongs in a VM test, before a timer finds it on the host.
- **The set's clock is hours behind at a boot** (2 h 28 min on 2026-12-20, corrected later): a file's time from before the correction proves nothing about a boot. The proof is the age of the kernel, which the hook writes itself.
- **The set keeps no journal** (`/var/log/journal` and `/run/log/journal` do not exist); its log is `/tmp/var/log/legacy-log` (ramfs, gone at the next boot, rotated every few hours, and each SSH connection is a line of it).
- **The browser of the set does not read `/etc/ssl/certs`.** The hook mounted a copy of it with the authority of dnsblockd from 2026-12-18 to 2026-12-22, the jail of the browser carried the mount, every fact of `television-apply` read well, and the browser refused the dashboard for as long ([The certificate of the dashboard](#the-certificate-of-the-dashboard)). A test that had read the mount would have passed as well: a fix for a question of trust is proven by the client loading the page, from the access log of the server.
- **The hook watch of the running generation undoes a newer hook put on the set by hand.** `nix run .#television` from a newer tree writes its hook, and ten minutes later the watch of the deployed generation finds the difference, applies its own (older) hook and reads the set as equal again (2026-12-23, 01:58:12): a change to the hook reaches the set for good with the deploy that carries it.
- **`luna://com.webos.applicationManager/close` closes nothing by app id** (`no app matched by pid` for `id` and for `processId`); `closeByAppId` with an `id` does.
- **`certutil -L -n <name>` prints no certificate.** The PEM form a fingerprint is read from needs `-a`: `certutil -L -a -n <name> | openssl x509 -noout -fingerprint -sha256`. And `certutil -A` with a certificate the database already holds under another name exits 0 and adds nothing.
- **The label of a fingerprint is the spelling of the tool, not the answer.** `openssl x509 -fingerprint -sha256` prints `SHA256 Fingerprint=` up to OpenSSL 3.4 and `sha256 Fingerprint=` from 3.5 on, the bytes the same. The apply script stripped one spelling and read two equal certificates as different on a stand-in with the newer tool (2026-12-26); it strips the label whatever its case since, and the tool of the set is the older one.

## Related

- [television-dashboard.md](television-dashboard.md): the screen this host serves for the television.
- [display-telemetry.md](display-telemetry.md): what evo-x2 reads about the set on `DP-2`, and the research note on its firmware and hotel mode.
- [pkgs/television/README.md](../../pkgs/television/README.md): the files that live on the television and the script that puts them there.
- [home-assistant.md](home-assistant.md): the instance the pairing step writes into.

## The browser remote

**Live:** `modules/nixos/services/home-assistant-television-browser.nix` (`services.home-assistant.television-browser.enable`, on evo-x2), beside the pairing module, since generation 1080 (2026-12-22 17:38). Home Assistant loads its six scripts, its three helpers, its three `shell_command` services and its dashboard, and the client runs inside the unit's sandbox. It ran on the set the same evening: 25 runs from the dashboard between 20:50 and 21:14, every script finished, and the client returned 0 on each of its 14 runs. The second wave of 2026-12-22 is live since generation 1081 (22:17 that day): a call without its field stops with a message.

### What it is

Home Assistant's stock `webostv` integration can neither open a page nor move a pointer, click or scroll. webOS keeps those on a second websocket (the input socket) that only a paired client reaches. The module adds what is missing, on evo-x2, with `services.home-assistant.television-browser.enable`. It needs `services.home-assistant.television.enable` (the pairing module beside it): the client runs with the key of Home Assistant's own pairing record (`services.home-assistant.television.stateDirectory`, read-only).

- **The client** (`services.home-assistant.televisionBrowserScript`, internal) is a one-shot Python client. One run is one session for one command: it registers, sends its frames, waits 250 ms and closes; one run takes about 0.6 s on the set. The websocket is TLS whose certificate the client does not verify, and its register request carries the pairing key: whatever answers at the set's address receives it. The address is the set's own LAN record, so this takes a machine on the LAN between evo-x2 and the set; a pinned certificate is an open improvement (a row in `docs/todo/services.md`).
- **Three `shell_command` services run it:** `shell_command.television_input_move`, `shell_command.television_input_scroll` and `shell_command.television_input_click`. They take `dx`, `dy` and `times`.
- **Three helpers hold what the scripts need:** `input_text.television_browser_url` ("TV browser address"), `input_text.television_browser_text` ("TV browser text") and `input_select.television_browser_step` (Fine, Aim, Travel; Aim at the start).

### Use it from Home Assistant

Six script entities do the work; an automation, the dashboard or Developer tools calls them with their fields:

| Script                             | Fields                                                 | What it does                                                                                                                                                             | One step                                                            |
| ---------------------------------- | ------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------- |
| `script.television_browser_open`   | `url`, or none                                         | opens the browser at `url`, or at the address helper when the field is left out, through `webostv.command` `system.launcher/open`                                        | no step                                                             |
| `script.television_browser_move`   | `direction` (up, down, left, right), `steps` (1 to 20) | Fine: the integration's own arrow buttons, one press per step; Aim: `shell_command.television_input_move`, one frame of value 5 per step; Travel: the same with value 10 | Fine 4 device px, Aim about 31 device px, Travel about 58 device px |
| `script.television_browser_scroll` | `direction` (up, down), `steps` (1 to 40)              | `shell_command.television_input_scroll`, one frame per step                                                                                                              | about 53 CSS px, whatever the value                                 |
| `script.television_browser_click`  | none                                                   | `shell_command.television_input_click`: one click of the left button at the pointer                                                                                      | no step                                                             |
| `script.television_browser_key`    | `key` (back, home, enter)                              | the button, through `webostv.button`                                                                                                                                     | no step                                                             |
| `script.television_browser_type`   | `text`, or none                                        | the text, or the text helper, through `webostv.command` `com.webos.service.ime/insertText` with `replace: false`                                                         | no step                                                             |

Typed text lands in the field of the page that has the focus, so a click into the field comes first.

Every script starts with the same guard: while `media_player.television` is off, unavailable or has no state, nothing is sent and the script stops with a message. A failed client run stops the script with the client's own words: the script reads `returncode` and `stderr` of the `shell_command`.

A call without `direction`, or without `key`, stops the script with a message that names the field. The three `shell_command` services can be called without arguments too: the client then refuses with its own words (`a move of 0 0 moves nothing: give a direction`) where Home Assistant's template named only a missing variable before 2026-12-22 (live since generation 1081). `move` without values is refused before the client connects; `scroll` without values is too since 2026-12-23 (in the tree, live with the next deploy; until then it reaches the set with a frame of 0). `click` without `times` is one click at the pointer on the set, wherever it stands.

Every run leaves a trace (Settings, Devices and services, Scripts, the script's menu, Traces): who ran it, each service call with its answer, and the message when a guard ended it. Over the websocket the same is `trace/list` and `trace/get` of the `script` domain.

**The dashboard "TV browser"** is the YAML dashboard at `hass.home.lan/tv-browser` (`tv-browser.yaml`, written by the module, admin only). It shows a notice when the television is off, a row Open, Back, Home, Type, Enter, the three helpers, and a pad of three rows: scroll up / up / scroll down, left / click / right, Fine / down / Travel. A tap on an arrow moves one step, a held one five; a tap scrolls five steps, a hold twenty.

### What is proven, and what is not

- **Inside Home Assistant (2026-12-22, generation 1080):** the three services, called against a set that was off, ran the client under the unit's Python, read the key, reached the network and returned 1 after about 9 s (the connect timeout). The six scripts and the three helpers stand in the instance.
- **In nix:** the selftest of the client (40 checks against three fake televisions since 2026-12-23, 39 before), the config gate on the rendered configuration, all assertions of evo-x2, and the two negative legs of the group `hatv` with their control.
- **On the set, through Home Assistant (2026-12-22, 20:50 to 21:14, the owner's hand):** 25 runs of the six scripts in the stored traces, all finished. The first, at 20:50:42 with the set still off, stopped at the guard with its message. The three scripts that run the client did so 14 times (`move` 5, `scroll` 4, `click` 5) and the client returned 0 each time (`1 move frame(s) sent to the television`, about 0.8 to 0.9 s a run); `open`, `key` and `type` went through the `webostv` integration.
- **The second wave in the running instance (2026-12-23 01:43, generation 1081):** `move`, `key` and `scroll`, each called without its field, stopped in a millisecond at their second step with the new message; `shell_command.television_input_move` without fields answered 200 and the client's return code 2 in 0.3 s, where the same call gave 500 `UndefinedError` the evening before.
- **The dashboard's configuration is served:** over the websocket, `lovelace/config` for `tv-browser` answers one view, "Remote", with its six sections and every button.
- **Open:** a page's own log of a run made through Home Assistant (the frames of this client landed on a probe page on 2026-12-21, run from evo-x2 directly); the dashboard seen rendered in a browser (six headless loads on the night of 2026-12-23, under another session's deploy, showed its sidebar entry and its page title and never its cards); one clean series for the pointer step.

### The laws of the set's input

Measured on this set (webOS 6.5.3) on 2026-12-21 with a probe page. They are measurements, not promises:

- **A move frame is one pointer step and gets no acknowledgement.** Its step is 12 device px for a value of 1, 31 for 5 and 58 for 10 to 49 (9.6, 24.8 and 46.4 CSS px at a device pixel ratio of 1.25).
- **The step depends on timing too.** Frames 0.4 s apart with a value of 10 gave 31 px, not 58.
- **Values of 50 and more are unreliable:** 50 moved nothing in one batch and a whole step in another.
- **One scroll frame is one step of about 53 CSS px** (about 66 device px) whatever its value, and **a negative dy scrolls down.**
- **The `ENTER` button is a click at the pointer,** like a click frame.
- **The arrow buttons move 4 device px** (3.2 CSS px) per press.
- **The browser reports Chrome 87** (`Chrome/87.0.3945.79`, read again in the site's access log on 2026-12-23), with a viewport of 1536 by 856 CSS px. LG's table of web engines lists Chromium 79 for webOS TV 6.x and Chromium 87 for webOS TV 22 ([LG](https://webostv.developer.lge.com/develop/specifications/web-api-and-web-engine)), so this set's engine is newer than the one its generation launched with, or its string is; which of the two was not probed.
- **A register manifest must ask for all the permissions the pairing record holds,** or the set answers `401 insufficient permissions` for the input socket.

### When something does not move

- **The set is off, unavailable or has no state.** Every script stops with a message before it sends anything; off, the dashboard shows its notice.
- **`sensor.tv_state` reads `absent` while the set answers.** That sensor is the kernel's view of the set's HDMI link, not its power ([docs/services/display-telemetry.md](./display-telemetry.md), the trap of 2026-12-19). The remote reads `media_player.television`: while that is on, it runs.
- **The set is on another source.** The browser is not in front; press Open (the probe page's log showed `system.launcher/open` opening it from the background).
- **A refusal that names permissions** (`401 insufficient permissions` for the input socket). The pairing record and the register disagree: re-pair with the pairing step (above); `--forget` makes a new key and pairs again.
- **Exit 1 from the client.** The set is unreachable, there is no key, or the set refused it; the script stops with the client's words from `stderr`. Exit 0 is sent, exit 2 is usage (an argument the client does not take).
- **A move that lands short or long.** Frames get no acknowledgement and the step depends on how far apart they come: take it as a nudge, and press again.
- **Not recorded yet.** That a frame sent through Home Assistant visibly changed the page: the remote ran on the set by hand on 2026-12-22 (above) and the frames of the same client landed on a probe page the day before, but no page log exists of a run made through Home Assistant.

### Files

- `modules/nixos/services/home-assistant-television-browser.nix`: the module (the client, the three `shell_command` services, the helpers, the six scripts and the dashboard); live since generation 1080 (2026-12-22).
- `docs/services/lg-tv.md`: this runbook, the section you are reading.
- `flake/parts/checks/selftests.nix`: the selftest, `checks.x86_64-linux.home-assistant-television-input-selftest`.
