# SystemNix issue draft: LAN NTP server

Title: time-server: evo-x2 serves NTP to the LAN (chrony); every host keeps the public pool as fallback

---

## What

One time server on the LAN. evo-x2 runs chrony, keeps syncing to the public pool as today, and answers NTP on UDP 123 for `192.168.1.0/24`. Every host lists evo-x2 first and its public servers after it: with evo-x2 up, a correct clock needs neither the WAN nor a resolver, and with evo-x2 down nothing changes from today.

## Why

File and line references are at `214f2ad8d`.

- Nothing serves time on the LAN. On evo-x2 no process listens on UDP 123 (`ss -lun`), and one 48-byte mode-3 request each to `192.168.1.1`, `.150`, `.151` and `.152` got no answer within 5 s (2026-12-11). Every NixOS host syncs straight to the internet: evo-x2, kaby and broadwell through NixOS's stock `0.nixos.pool.ntp.org` list (no `timeServers` override in the tree), rpi3-dns through three fixed public addresses (`platforms/nixos/rpi3/default.nix:126-130`).
- Two hosts start every boot on a wrong clock and wait for the WAN: rpi3-dns at the image epoch until the first NTP jump (`docs/services/rpi3-dns.md:296-299`), broadwell five years off (`docs/services/broadwell.md:143`).
- The pool is a list of names. evo-x2 resolves them through `127.0.0.1` (dnsblockd) first, `9.9.9.9` second (`/etc/resolv.conf`), so its time source depends on a resolver. The Pi escapes that only because it has no DNS at boot and was given addresses.
- A wrong clock turns into a browser error. The block page certificate is minted from the host clock, so a clock behind its clients makes every blocked domain `CERT_NOT_YET_VALID` (`docs/services/dnsblockd.md:200-204`). The 2026-08-22 Mac session closed with "Consider a LAN NTP anchor (evo-x2 serving time)" (`docs/status/archived/2026-08-22_07-01_dnsblockd-h2-blockpage-bug-mac-debugging.md:105`).
- Nothing tracks it: no issue, open or closed, matches `NTP` or `chrony`, and `TODO_LIST.md`, `ROADMAP.md` and `FEATURES.md` carry no row. The three 2026-12-04 Pi bring-up reports in `docs/status/` listed "evo-x2 as LAN NTP server" as a ROADMAP candidate (rows 31, 34, 35); it never became one.

## Steps

- [ ] `modules/nixos/services/time-server.nix` (`services.time-server`, off by default) on top of the upstream module: `services.chrony.enable`, the pool as `servers`, and the allowed subnet (default `192.168.1.0/24`) as an `allow` line through `extraConfig` (the module has no client-access option: nixpkgs `c555305170`, `nixos/modules/services/networking/ntp/chrony.nix:224`). chrony switches timesyncd off on the server (`chrony.nix:266`) and its unit is hardened already (`chrony.nix:301-364`). Enabled for evo-x2 next to `infra-health.enable` (`platforms/nixos/system/configuration.nix:1380`).
- [ ] An assertion that the server never lists its own address as a source, with legs in `scripts/negative-test-lints.sh`. `services.chrony.servers` defaults to `networking.timeServers` (`chrony.nix:83`), the same option the clients get.
- [ ] `123` in `lib/ports.nix`; it is not registered today. No firewall rule: the LAN interface is trusted (`platforms/nixos/system/networking.nix:44-45`) and WAN stays denied by default.
- [ ] Clients keep timesyncd and list evo-x2's address first: `networking.timeServers = [ "192.168.1.150" ] ++ <public servers>`. NixOS renders the option as `FallbackNTP=`, the list in use on evo-x2 (`LinkNTPServers=` and `SystemNTPServers=` are empty), and timesyncd "will contact all configured system or per-interface servers in turn, until one responds" (`timesyncd.conf(5)`, systemd 262). So a dead evo-x2 falls through to the public list. rpi3-dns (`platforms/nixos/rpi3/default.nix:126`, the three public addresses stay), kaby, broadwell.
- [ ] Watch it: `services.prometheus.exporters.chrony` (nixpkgs `c555305170`, `nixos/modules/services/monitoring/prometheus/exporters.nix:56`; its default port `9123` goes into `lib/ports.nix` too) with a SigNoz rule for "evo-x2 unsynced", and an NTP probe with a route in the infra health bridge, because Gatus reads HTTP only (`docs/services/infra-health.md:10`).
- [ ] `tests/test-time-server.nix`: two nodes and no WAN route; the client reports `NTPSynchronized=yes`. Second leg: server node stopped, the client syncs through the public list.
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

💘 Generated with Crush
