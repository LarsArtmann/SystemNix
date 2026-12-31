# SystemNix issue draft: LAN NTP server

Title: time-server: evo-x2 serves NTP to the LAN (chrony); every host keeps the public pool as fallback

---
## What

One time server on the LAN. evo-x2 runs chrony, keeps syncing to the public pool, and answers NTP on UDP 123 for `192.168.1.0/24`. Every host lists evo-x2 first and its public servers after it: with evo-x2 up a correct clock needs neither the WAN nor a resolver, with evo-x2 down nothing changes from today.

## Why

File and line references are at `c843f518d`.

- Nothing serves time on the LAN. On evo-x2 no process listens on UDP 123 (`ss -lun`), and one 48-byte mode-3 request each to `192.168.1.1`, `.150`, `.151`, `.152` got no answer within 5 s (2026-12-11). Every NixOS host syncs straight to the internet: evo-x2, kaby and broadwell through NixOS's stock `0.nixos.pool.ntp.org` list (no `timeServers` override in the tree), rpi3-dns through three fixed public addresses (`platforms/nixos/rpi3/default.nix:126-130`).
- Two hosts boot on a wrong clock and wait for the WAN: rpi3-dns at the image epoch until the first NTP jump (`docs/services/rpi3-dns.md:296-299`), broadwell five years off (`docs/services/broadwell.md:143`).
- The pool is a list of names. evo-x2 resolves them through `127.0.0.1` (dnsblockd), then `9.9.9.9` (`/etc/resolv.conf`), so its time source depends on a resolver. The Pi escapes that only because it has no DNS at boot and was given addresses.
- A wrong clock becomes a browser error. The block page certificate is minted from the host clock, so a clock behind its clients makes every blocked domain `CERT_NOT_YET_VALID` (`docs/services/dnsblockd.md:200-204`). The 2026-08-22 Mac session closed with "Consider a LAN NTP anchor (evo-x2 serving time)" (`docs/status/archived/2026-08-22_07-01_dnsblockd-h2-blockpage-bug-mac-debugging.md:105`).
- Nothing tracks it: no issue, open or closed, matches `NTP` or `chrony`; `TODO_LIST.md`, `ROADMAP.md` and `FEATURES.md` carry no row. The 2026-12-04 Pi bring-up reports listed "evo-x2 as LAN NTP server" as a ROADMAP candidate (`docs/status/`, rows 31, 34, 35); it never became one.

## Steps

- [ ] `modules/nixos/services/time-server.nix` (`services.time-server`, off by default) over the upstream module: `services.chrony.enable`, the pool as `servers`, and the allowed subnet (default `192.168.1.0/24`) as an `allow` line through `extraConfig`, the module's only place for it (nixpkgs `c555305170`, `nixos/modules/services/networking/ntp/chrony.nix:224`). chrony switches timesyncd off on the server (`chrony.nix:266`); its unit is hardened already (`chrony.nix:301-364`). Enabled for evo-x2 next to `infra-health.enable` (`platforms/nixos/system/configuration.nix:1380`).
- [ ] An assertion that the server never lists its own address as a source, with legs in `scripts/negative-test-lints.sh`: `services.chrony.servers` defaults to `networking.timeServers` (`chrony.nix:83`), the option the clients get.
- [ ] `123` in `lib/ports.nix` (not registered today). No firewall rule: the LAN interface is trusted (`platforms/nixos/system/networking.nix:44-45`), WAN stays denied by default.
- [ ] Clients keep timesyncd and list evo-x2 first: `networking.timeServers = [ "192.168.1.150" ] ++ <public servers>` (NixOS renders it as `FallbackNTP=`, the list in use here). timesyncd "will contact all configured system or per-interface servers in turn, until one responds" (`timesyncd.conf(5)`, systemd 262), so a dead evo-x2 falls through. rpi3-dns (`platforms/nixos/rpi3/default.nix:126`, the three public addresses stay), kaby, broadwell.
- [ ] Watch it: `services.prometheus.exporters.chrony` (nixpkgs `c555305170`, `nixos/modules/services/monitoring/prometheus/exporters.nix:56`; its default port `9123` goes into `lib/ports.nix` too) with a SigNoz rule for "evo-x2 unsynced", plus an NTP probe and route in the infra health bridge, because Gatus reads HTTP only (`docs/services/infra-health.md:10`).
- [ ] `tests/test-time-server.nix`: two nodes, no WAN route, the client reports `NTPSynchronized=yes`; second leg with the server node stopped, the client syncs through the public list.
- [ ] Gates and docs: nix-import-lint reachability, doc-counts re-stamp, runbook `docs/services/time-server.md`, FEATURES row, DOMAIN_LANGUAGE term.

## To verify

- From another LAN host: a 48-byte mode-3 request to `192.168.1.150:123` gets a mode-4 reply, and `timedatectl timesync-status` names `192.168.1.150`.
- `chronyd` stopped on evo-x2: the same client's `timesync-status` names a public server again.
- From outside the LAN: no answer on UDP 123.
- `chronyc tracking` on evo-x2 shows a selected public source.

## Open questions

- Does rpi3-dns serve too, as a second source for the windows when evo-x2 is down, or stay a client?
- macOS: which declarative route sets the time server (a configuration profile, or `systemsetup` in an activation script)? Not checked.
- With the WAN gone, does evo-x2 keep serving its free-running clock or report itself unsynced?

Out of scope: DHCP option 42, a keepalived address for time, authenticated NTP (NTS), the router.
---

## Appendix (2026-12-12): GPS on the Pi

rpi3-dns gets a GNSS receiver with a PPS output and becomes the reference: stratum 1, no WAN needed. evo-x2 follows the Pi before the public pool and keeps serving the LAN as above; the other hosts stay unchanged. That settles the first and third open question.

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
  Steps on top of the list above:

- [ ] Overlay first, no hardware needed: `pps-gpio` for GPIO 18 through `hardware.raspberry-pi.configtxt.deviceTreeOverlays` (nixos-hardware `raspberry-pi/common/config-txt.nix`), `config.txt` on the card updated, `/dev/pps0` exists after the reboot.
- [ ] gpsd on the Pi (`services.gpsd`, gpsd 3.28 in nixpkgs `c555305170`) on the HAT's USB-serial device; chrony takes the coarse time from gpsd over `SOCK` and the pulse from `/dev/pps0`, locked to the gpsd refclock. The exact lines follow gpsd's time-service how-to; not checked here.
- [ ] The Pi keeps its three public servers as sources for when the receiver has no fix, and does not list evo-x2.
- [ ] The Pi answers NTP for the LAN: `123` in `lib/ports.nix` and an accept rule pinned to the LAN source, like the node-exporter one (`platforms/nixos/rpi3/default.nix:137-146`). Clients keep evo-x2 first as above.
- [ ] evo-x2 lists `192.168.1.151` before the pool.
- [ ] Docs: runbook, FEATURES row, DOMAIN_LANGUAGE term.

To verify, on the hardware:

- `chronyc sources` on the Pi shows the GPS refclocks selected, and `chronyc tracking` on evo-x2 names the Pi.
- WAN cable out for 10 minutes: the Pi stays stratum 1 and evo-x2 stays on the Pi.
- Antenna off for 10 minutes: the Pi stays synced through its public servers and evo-x2 does not switch.

Out of scope for this part: NTS (authenticated NTP), making the built-in UARTs work, DCF77.

💘 Generated with Crush
