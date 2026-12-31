# SystemNix issue draft: a LAN time server on the Pi

Title: time-server: the Pi serves NTP to the LAN (chrony); every other host lists it before the public pool

Posted as LarsArtmann/SystemNix#153 on 2026-12-19 (rewritten from the evo-x2 design of 2026-12-12).

---
## What

One time server on the LAN, on rpi3-dns. The Pi runs chrony, keeps syncing to its three public addresses, and answers NTP on UDP 123 for `192.168.1.0/24`. Every other NixOS host lists the Pi first and its public servers after it: with the Pi up a correct clock needs neither the WAN nor a resolver, with the Pi down nothing changes from today.

The serving host moved from evo-x2 to the Pi on 2026-12-18, in two steps: first this one, with no hardware; second the GPS receiver of the appendix. evo-x2 is the host that switches generations and reboots, and a server there needed a firewall rule on the trusted LAN interface. The Pi has run since 2026-12-05, already carries the pinned-port firewall model (`platforms/nixos/rpi3/default.nix:146-148`), is the one host with no RTC, so the one that most needs a correct clock at boot, and chronyd takes 6.5 MB of its 885 MB.

## Why

File and line references are at `bd00efed4` and nixpkgs `23bf3288d8`, the lock of 2026-12-18.

- Nothing serves time on the LAN. One 48-byte mode-3 request each to `192.168.1.1`, `.47`, `.150`, `.151` and `.152` got no answer within 5 s (2026-12-18, 19:30 CET). Every NixOS host syncs straight to the internet: evo-x2, kaby and broadwell through NixOS's stock `0.nixos.pool.ntp.org` list (no `timeServers` override in the tree), rpi3-dns through three fixed public addresses (`platforms/nixos/rpi3/default.nix:127`).
- Two hosts boot on a wrong clock and wait for the WAN: rpi3-dns at the image epoch until the first NTP jump (`docs/services/rpi3-dns.md`), broadwell five years off (`docs/services/broadwell.md`).
- The pool is a list of names. evo-x2 resolves them through `127.0.0.1` (dnsblockd), so its time source depends on a resolver. The Pi escapes that only because it has no DNS at boot and was given addresses.
- A wrong clock becomes a browser error. The block page certificate is minted from the host clock, so a clock behind its clients makes every blocked domain `CERT_NOT_YET_VALID` (`docs/services/dnsblockd.md`). The 2026-08-22 Mac session closed with "Consider a LAN NTP anchor" (`docs/status/archived/2026-08-22_07-01_dnsblockd-h2-blockpage-bug-mac-debugging.md`).
- Nothing tracked it before this issue: no open or closed issue matched `NTP` or `chrony`; `TODO_LIST.md`, `ROADMAP.md` and `FEATURES.md` carried no row.

## Design

| Host                       | Role  | Runs              | Time sources                                                        |
| -------------------------- | ----- | ----------------- | ------------------------------------------------------------------- |
| rpi3-dns (`192.168.1.151`) | server | chronyd           | `162.159.200.1`, `162.159.200.123`, `216.239.35.0`                  |
| evo-x2, kaby, broadwell    | client | systemd-timesyncd | `192.168.1.151` first, then `0.` to `3.nixos.pool.ntp.org`          |
| kaby install image         | none  | systemd-timesyncd | the four pool names alone: the medium boots on any network           |

What the server does when things fail, measured on 2026-12-18 with chronyd 4.9 in a throwaway network namespace on evo-x2 and run as a VM test with three nodes and no WAN (`tests/test-time-server.nix`):

- Booted with the WAN down (no RTC): it answers `mode=4 stratum=0 leap=3` and its unit stays active. systemd-timesyncd drops that (`Server is not synchronized. Disconnecting.`, `src/timesync/timesyncd-manager.c`: leap 3, stratum 0 or stratum 16 and above) and takes the next server of its list.
- Its sources gone: chronyd logs `Can't synchronise: no selectable sources` 9 s after the last one vanished (polls of 1 to 4 s) and keeps answering `stratum=2 leap=0`. For the 96 s observed the root dispersion grew by 0.35 ms. The server does not report itself unsynchronised when the WAN goes: the LAN follows one drift-corrected clock.
- Its sources back: slow on the server, and that is a limit of this step. A chronyd that started without its sources polls them again only after its interval has doubled (64 s, then 128 s, up to 1024 s) and needs a few answers before it selects one. In the VM test the server had not selected a reference that came up 60 s into its life 180 s later. So after a boot without WAN the Pi has a correct clock again some minutes to half an hour after the WAN returns; a chronyd started with the WAN up synchronises in seconds. The test starts the server's chronyd afresh for that reason.
- Time back on the server: a client that had dropped it returns. timesyncd retries every 15 s, the interval growing by a third of itself up to 6 minutes (`src/timesync/timesyncd-manager.h`), so no restart is needed; the VM test proves this leg without restarting the client.
- Memory: 6,488 kB resident (VmHWM, unsynchronised, the x86_64 build).

## Steps

Step 1, no hardware (in tree since 2026-12-19; `378c4e57f` carries the module, its two tests and its runbook, the host and doc lines ride the auto-commit daemon's commits of the same hour, and none of it was pushed at the time of writing; deploy pending on every host):

- [x] `modules/nixos/services/time-server.nix` (`services.time-server`) over the upstream module: `services.chrony.enable` and the allowed subnet as an `allow` line through `extraConfig`, the module's only place for it (`types.lines`, nixos/modules/services/networking/ntp/chrony.nix:224). The server's sources are not a second list: `services.chrony.servers` defaults to `networking.timeServers` (`chrony.nix:83`), the three public addresses the Pi already has. chrony switches timesyncd off there (`chrony.nix:266`). Enabled in the Pi's host file, `systems/rpi3-dns.nix`, which also turns the upstream module's RTC tracking off (the Pi has no RTC).
- [x] Four assertions, each with a leg in `tests/test-time-server-config.nix`: a host is the server or a client, never both; the server never names its own address as a source; a client never names its own address as the server; the server runs behind the firewall.
- [x] `123` in `lib/ports.nix` and one accept rule pinned to the LAN source, like the node-exporter one beside it. The Pi keeps the explicit-port model.
- [x] Clients keep timesyncd and list the Pi first: `networking.timeServers` in one definition at `mkBefore` priority, the Pi and then the four pool names read from that option's declaration. A definition at any priority replaces an option's default, which the eval test caught on the first draft: a bare `mkBefore [ address ]` had left every client with the Pi as its only server. The kaby install image keeps the plain list.
- [x] `tests/test-time-server.nix`: three nodes, no WAN. Without a source the server answers stratum 0 and the client does not follow; with a source up the server synchronises to it and the client to the server, through the server's rule; the client's rendered list names the server first. The server's chronyd is started afresh once its source is up, for the reason above.
- [x] Gates and docs: nix-import-lint reachability, doc-counts re-stamp, runbook `docs/services/time-server.md`, FEATURES row, DOMAIN_LANGUAGE terms.
- [ ] Deploy: the Pi first (`nix run .#deploy-rpi3`), then evo-x2, kaby and broadwell with their next deploys. Not done by 2026-12-19 12:40 CET: the deploy gates refused on both days (IO pressure and guard trips on 2026-12-18; five more trips in the hour to 12:30 on 2026-12-19), so no host has it live. The row `Deploy the LAN time server` in `docs/todo/services.md` carries the order.
- [ ] Watch it: an NTP probe and route in the infra health bridge on evo-x2 (Gatus reads HTTP only, `docs/services/infra-health.md`), with a Gatus check and a tile. Not built.

Step 2, with hardware: the appendix below.

## To verify

- From evo-x2: one 48-byte mode-3 request to `192.168.1.151:123` gets a mode-4 reply with `leap=0`, and `timedatectl timesync-status` names `192.168.1.151`.
- `chronyd` stopped on the Pi: the same `timesync-status` names a public server again.
- From outside the LAN: no answer on UDP 123.
- WAN cable out for 10 minutes: `chronyc tracking` on the Pi keeps `Leap status : Normal` and evo-x2 stays on the Pi.

## Open questions

- macOS: which declarative route sets the time server (a configuration profile, or `systemsetup` in an activation script)? Not checked.

Out of scope: DHCP option 42, a keepalived address for time, authenticated NTP (NTS), the router, a second LAN server.
---

## Appendix (2026-12-12): GPS on the Pi

rpi3-dns gets a GNSS receiver with a PPS output and becomes the reference: stratum 1, no WAN needed. The clients do not change: they list the Pi first, as step 1 built it. That settles what was the third open question of the first version of this issue (answered above, by measurement); the first, a second LAN server, is out of scope.

Read-only probes of the Pi, 2026-12-11 and 2026-12-12 (`ssh root@192.168.1.151`, kernel 6.18.65):

- `pps-gpio` is in the booted kernel and not loaded. Nothing creates `/dev/pps0` yet.
- The `pps-gpio` overlay is on the firmware partition, and `config.txt` there carries `dtoverlay=vc4-kms-v3d` and `dtparam=audio=on`. The line `dtoverlay=pps-gpio,gpiopin=18` is the missing piece. That partition (`mmcblk0p1`, `FIRMWARE`, 30 MB) is not mounted and no deploy writes it: it is a step on the card by hand.
- USB-serial drivers are in the kernel: `pl2303`, `ch341`, `cp210x`, `ftdi_sio`, `cdc-acm`.
- Neither built-in UART exists: no `/dev/ttyS0`, `/dev/ttyAMA0` or `/dev/serial0`, and `bcm2835-aux-uart` fails its probe (`unable to register 8250 port`, `-22`). NMEA has to come in over USB.
- 246 MB available; chrony and gpsd are small daemons.

chrony 4.9 has no NMEA driver, its six are PPS, SOCK, SHM, PHC, RTC and SENSOR: the receiver arrives through gpsd and the `SOCK` refclock, and the kernel PPS device is a `PPS` refclock that needs another time source to complete its samples (`chrony.conf(5)` 4.9).

Parts, chosen 2026-12-12 (prices and stock as seen that night):

- Accuracy is the goal, so the pulse goes over GPIO, never over USB: a USB-carried pulse is 0.5 ms by Navisys' own flyer.
- Timing-grade pick: Waveshare NEO-M8T GNSS TIMING HAT, USD 109.99 at [Waveshare](https://www.waveshare.com/neo-m8t-gnss-timing-hat.htm), in stock, freight quoted by hand and Polish import VAT on top. No shop in Poland or the EU was found for it. The timing chip keeps the pulse with a single satellite ("high availability even with one single satellite"), PPS on GPIO 18, NMEA over USB ([wiki](https://www.waveshare.com/wiki/NEO-M8T_GNSS_TIMING_HAT)).
- Same accuracy while the receiver has a fix, a third of the price: Waveshare MAX-M8Q GNSS HAT. In stock at [Welectron](https://www.welectron.com/Waveshare-18233-MAX-M8Q-GNSS-HAT_1), €36.90 plus €9.90 UPS to Poland; listed at [Kamami](https://kamami.pl/moduly/1182345-waveshare-18233-max-m8q-gnss-hat-for-raspberry-pi-multi-constellation-receiver-support-gps-beidou-galileo-glona.html) in Poland, 134.64 zł, out of stock with a four-week lead. Its PPS pin sits on GPIO 18 and its NMEA can leave through the onboard CP2102, so the dead UARTs do not matter ([wiki](https://www.waveshare.com/wiki/MAX-M8Q_GNSS_HAT), [schematic](https://files.waveshare.com/upload/e/e0/MAX-M8Q_GNSS_HAT_Sch.pdf)); the wiki's own NTP guide uses `dtoverlay=pps-gpio,gpiopin=18`. Open on arrival: whether the 40-pin header comes soldered, the listing does not say.
- Only if the Pi is too far from a window: an antenna with a longer cable, u.FL on the HAT.
  Steps on top of step 1:

- [ ] Overlay first, no hardware needed: `pps-gpio` for GPIO 18 through `hardware.raspberry-pi.configtxt.deviceTreeOverlays` (nixos-hardware `raspberry-pi/common/config-txt.nix`), `config.txt` on the card updated, `/dev/pps0` exists after the reboot.
- [ ] gpsd on the Pi (`services.gpsd`, gpsd 3.28 in nixpkgs `c555305170`) on the HAT's USB-serial device; chrony takes the coarse time from gpsd over `SOCK` and the pulse from `/dev/pps0`, locked to the gpsd refclock. The exact lines follow gpsd's time-service how-to; not checked here.
- [ ] The Pi keeps its three public servers as sources for when the receiver has no fix.
- [x] The Pi answers NTP for the LAN, and every client lists it first: step 1.
- [ ] Docs: runbook, FEATURES row, DOMAIN_LANGUAGE term.

To verify, on the hardware:

- `chronyc sources` on the Pi shows the GPS refclocks selected, and `chronyc tracking` on evo-x2 names the Pi.
- WAN cable out for 10 minutes: the Pi stays stratum 1 and evo-x2 stays on the Pi.
- Antenna off for 10 minutes: the Pi stays synced through its public servers and evo-x2 does not switch.

Out of scope for this part: NTS (authenticated NTP), making the built-in UARTs work, DCF77.

💘 Generated with Crush
