# LAN Time Server (chrony on rpi3-dns)

**Module:** `modules/nixos/services/time-server.nix` (`services.time-server`: the server on rpi3-dns, the client on evo-x2, kaby and broadwell)
**Server daemon:** chronyd through the nixpkgs module `services.chrony`, which switches `systemd-timesyncd` off on that host
**Port:** UDP `123` (`lib/ports.nix` `ntp`), admitted by one firewall rule for the LAN subnet
**State:** live on rpi3-dns since 2026-12-20 01:35 (generation 13; the deploy of 2026-12-19 21:19 ran 4 h 15 min, most of it the copy of 1162 paths onto the SD card) and on evo-x2 as a client since generation 1074 (2026-12-19 23:39). kaby is off. broadwell has the client half since generation 13 (2026-12-20 14:46, the deploy that carried `hwid`), its re-anchor timer included. On evo-x2 the clients' re-anchor timer is in tree since 2026-12-20, deploy pending

## What it is and why

One time server on the LAN. rpi3-dns runs chrony, keeps syncing to the three public addresses it always used and answers NTP for `192.168.1.0/24`. Every other NixOS host lists the Pi first and its public servers after it.

- With the Pi up a correct clock needs neither the WAN nor a resolver. Before this, every host synced straight to the internet: evo-x2, kaby and broadwell through the names of `0.nixos.pool.ntp.org` (resolved through dnsblockd), the Pi through three addresses it only has because it has no DNS at boot.
- In a WAN outage the LAN follows one drift-corrected clock instead of four independent oscillators (evo-x2's reads -39 ppm in `timedatectl timesync-status`).
- With the Pi down, hung or without time nothing changes: each client keeps its public servers as the next entries of its list. The Pi's failure costs the client its LAN source until the re-anchor returns it (next section), nothing else, which is the whole safety argument for putting the server on the least reliable machine of the fleet.

Out of scope: DHCP option 42 (phones and laptops keep their own servers), a second LAN server, authenticated NTP (NTS), the router, the MacBook (it keeps the macOS default). The GPS receiver that would make the Pi a stratum-1 reference with no WAN at all is step 2 of [LarsArtmann/SystemNix#153](https://github.com/LarsArtmann/SystemNix/issues/153): nothing is bought, and the client half does not change when it arrives.

## What each host does

| Host                       | Role   | Runs              | Time sources                                                                      |
| -------------------------- | ------ | ----------------- | --------------------------------------------------------------------------------- |
| rpi3-dns (`192.168.1.151`) | server | chronyd           | `162.159.200.1`, `162.159.200.123`, `216.239.35.0` (its `networking.timeServers`) |
| evo-x2, kaby, broadwell    | client | systemd-timesyncd | `192.168.1.151` first, then `0.` to `3.nixos.pool.ntp.org`                        |
| kaby install image         | none   | systemd-timesyncd | the four pool names alone: the medium boots on any network                        |

The server's sources are not a second list: `services.chrony.servers` defaults to `networking.timeServers`, the option every NixOS host already has. The client's list is one definition: the Pi, then `services.time-server.client.fallbackServers` (by default the four pool names, read from the declaration of `networking.timeServers` so the two cannot drift). The module adds `allow <subnet>` to `chrony.conf` (loopback is always allowed by chrony itself), one `iptables` rule pinned to the LAN source, like the node_exporter rule beside it, and nothing else. The server is enabled in the Pi's host file, `systems/rpi3-dns.nix`, which also turns the upstream module's RTC tracking off: the Pi has no RTC.

The five assertions of the module, each pinned by `tests/test-time-server-config.nix`: a host is the server or a client, never both; the server never names its own address as a source; a client never names its own address as the server; the server runs behind the firewall (without it UDP 123 would be open on every interface); a client runs systemd-timesyncd, whose list and re-anchor the client half sets.

## How a client picks its server

systemd-timesyncd walks its list in order and keeps the first server that answers. It goes on only when that server misses three replies, answers that it is not synchronised, or exceeds 5 s of root distance: then it takes the next address, the next name, and after the last name it waits one poll interval and starts again at the top. While a server answers, timesyncd never looks at an earlier one (`manager_connect`, `src/timesync/timesyncd-manager.c`, 262.2). A list with the Pi first therefore means the Pi whenever the client last looked, not whenever the Pi is up: a client that looked while the Pi was down or without time (the client's own deploy or boot, the Pi's restart, a WAN outage that emptied the Pi's clock) stays on a pool server until that one fails.

Seen live on the first night. evo-x2's deploy of 2026-12-19 23:35 restarted timesyncd with the Pi in its list two hours before the Pi served. Its journal reads `Timed out waiting for reply from 192.168.1.151:123` and then `Contacted time server 178.215.228.24:123 (0.nixos.pool.ntp.org)`, and timesyncd stayed there until a restart by hand at 03:10 on 2026-12-20, after which it named the Pi at once.

So every client runs the re-anchor: `time-server-reanchor.service`, started by `time-server-reanchor.timer` two minutes after boot and then every `services.time-server.client.reanchorEvery` (5 min). A run asks timesyncd which address it follows and ends when that is the Pi. Otherwise it sends one NTP request to the Pi and reads the answer's leap indicator, version, mode and stratum, the fields timesyncd judges: a server that is silent or without time leaves the clock alone. One that answers in sync gets timesyncd restarted, which is the walk again; the run ends when timesyncd names the Pi and fails, with a toast, when it does not. The unit runs as root with two tools and one address to reach (`IPAddressAllow` is the Pi). By hand the same is `systemctl restart systemd-timesyncd.service`.

## What the server does when things fail

Measured on 2026-12-18 with chronyd 4.9 (the binary-cache build for x86_64) in a throwaway network namespace on evo-x2, and run as a VM test (`tests/test-time-server.nix`, three nodes, no WAN):

- **The server has no time** (it booted with the WAN down; it has no RTC): it answers a client request with `mode 4, stratum 0, leap 3`, and the unit stays active without a restart. systemd-timesyncd drops such a server (`Server is not synchronized. Disconnecting.`, `src/timesync/timesyncd-manager.c`: leap 3, stratum 0 or stratum 16 and above) and connects to the next server of its list. The VM test's first leg is this boot: the client's clock stays unsynchronised.
- **The server lost its sources:** chronyd logs `Can't synchronise: no selectable sources` (9 s after the last source vanished, at polls of 1 to 4 s) and keeps answering `leap 0` with the stratum it had. For the 96 s observed every answer was `stratum=2 leap=0`; the root dispersion grew by 0.35 ms and the reference timestamp aged with the wall clock. The server does not report itself unsynchronised when the WAN goes: the LAN follows its drift-corrected clock. A source counts as unreachable after eight missed answers (chrony's reach register holds eight), so on a server polled at its stock intervals (64 s to 1024 s) that log line comes minutes to hours later; the answers do not change in the meantime.
- **The server's sources come back:** a chronyd that started without them returns on its own schedule, and it is slow. The poll interval of a source that does not answer doubles (64 s at first, then 128 s, up to 1024 s on the stock configuration) and chronyd needs a few answers before it selects one. Measured in the VM test: with the reference's chronyd active from about 60 s of the server's life on, the server had still not selected it 180 s later. That is the cost of a boot without WAN: the Pi has a correct clock again some minutes to half an hour after the WAN returns, and the LAN follows its free-running clock in the meantime. A chronyd started with the WAN already up synchronises in seconds (`iburst`); the test starts the server's afresh for that reason.
- **The server has time again:** a client that had dropped it and has no other server that answers retries every 15 s, the interval growing by a third of itself up to 6 minutes (`NTP_RETRY_INTERVAL_MIN_USEC`, `NTP_RETRY_INTERVAL_MAX_USEC` in `src/timesync/timesyncd-manager.h`), and is back on the Pi within about 6 minutes without a restart (the VM test's second leg, where only the fallback answers meanwhile). A client that moved on to a server that answers stays there: the re-anchor brings it back ("How a client picks its server").
- **The server is down:** no answer, which is a timeout to timesyncd and costs one entry of its list.
- **Memory:** chronyd held 6.5 MB resident (VmHWM, one thread, 10 s, unsynchronised) on the x86_64 build. The Pi had 247 MB available against 885 MB when this was measured.

## Verify by hand

From the repo root (flake eval, rendered truth):

```
nix eval --raw .#nixosConfigurations.rpi3-dns.config.systemd.services.chronyd.serviceConfig.ExecStart
nix eval --raw .#nixosConfigurations.rpi3-dns.config.services.chrony.extraConfig
nix eval --raw .#nixosConfigurations.evo-x2.config.networking.timeServers --apply 'l: builtins.concatStringsSep " " l'
nix build --no-link .#checks.x86_64-linux.time-server-config .#checks.x86_64-linux.time-server
```

The first prints the chronyd command line of the generation; the second is `allow 192.168.1.0/24`; the third starts with `192.168.1.151`. The last line runs the two tests (the VM test boots three machines and takes a few minutes).

On the Pi, once deployed:

```
chronyc tracking
chronyc sources
ss -lun | grep ':123 '
iptables -S nixos-fw | grep -- '--dport 123'
systemctl is-active chronyd.service systemd-timesyncd.service
```

`chronyc tracking` shows `Leap status : Normal` and a selected public source while the WAN is up. The listener is `*:123`. The rule is the one line of the module. timesyncd reads `inactive`.

On evo-x2 or any other client:

```
timedatectl timesync-status
```

```
timedatectl show-timesync --property=ServerAddress --value
systemctl list-timers time-server-reanchor.timer
journalctl -u time-server-reanchor.service -n 5 -o cat
```

`192.168.1.151` (or `Server: 192.168.1.151` in `timedatectl timesync-status`) means the Pi serves this host. A public name means the Pi was skipped when timesyncd last looked or is not serving now: that is the documented fallback, not a fault of the client, and five minutes after the Pi answers in sync the re-anchor moves the client back. The re-anchor's journal says what its last run read and did.

One NTP request without a daemon, from any host with `python3` (it prints `stratum`, `leap` and `mode`; a Pi without time answers `stratum=0 leap=3 mode=4`, one with time a stratum of 2 or more with `leap=0`):

```python
import socket
client = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
client.settimeout(5)
client.sendto(b"\x1b" + 47 * b"\0", ("192.168.1.151", 123))
reply, _ = client.recvfrom(1024)
print("stratum=%d leap=%d mode=%d" % (reply[1], reply[0] >> 6, reply[0] & 7))
```

## Traps

- **`services.chrony.servers` is `networking.timeServers`.** The option the clients get is the one the server's sources come from. A host with both roles on would list itself; the module refuses that at eval.
- **The order of the client's list is the contract, and it needs the whole list in one definition.** A definition of `networking.timeServers` at any priority replaces the option's default: a bare `lib.mkBefore [ address ]` left every client with the Pi as its only server, which `tests/test-time-server-config.nix` caught on the module's first draft. The module defines the Pi and the fallback servers together at `mkBefore` priority, which sorts ahead of anything a host adds; timesyncd takes its servers in turn.
- **The rule is `iptables`, not `ip6tables`.** An IPv4 source in an ip6tables rule aborts the whole firewall script under `set -e`. IPv6 gets no NTP rule: clients use the IPv4 address.
- **The rule needs the firewall.** `networking.firewall.enable = false` on the server would open UDP 123 on every interface; the module refuses that too.
- **The unit is `Type = "notify"`.** chronyd reports ready once it is initialised; with `initstepslew` in the configuration that is after its first attempt to step the clock, which waits a few seconds per source that does not answer.
- **`services.chrony.extraConfig` is `types.lines`.** `allow` belongs there; the upstream module has no option for it.
- **A probe in bash is two datagrams if it is two `printf` calls, and `read` takes the whole datagram.** The re-anchor's request was two calls on its first build (a one-byte packet and a 47-byte one; chronyd drops a packet shorter than 48 bytes), and its answer was read in two `read` calls (the second found nothing: bash had taken the datagram). The first was caught by a harness against the real Pi with `timedatectl` and `systemctl` stubbed; the VM test now runs the real unit. One `printf`, one `read`, `LC_ALL=C` for the byte arithmetic.
- **A VM without a fallback that answers proves the wrong thing.** The first `tests/test-time-server.nix` listed four pool names no VM can resolve, so timesyncd had the Pi as its only server and found it again by itself: the test passed while every real client sat on a pool server. The client now lists the reference node as its fallback, the test has the client follow it first and proves the re-anchor's return.
- **The re-anchor is for systemd-timesyncd.** `NTP=` servers of timesyncd are retried for ever and `FallbackNTP=` is read only when no other server is known (`timesyncd.conf(5)`, and `manager_connect`), so there is no preferred-with-fallback shape in that daemon: one flat list plus the walk again.

## Related

- Issue: [LarsArtmann/SystemNix#153](https://github.com/LarsArtmann/SystemNix/issues/153) (this is its first step; the GPS appendix is the second).
- Tests: `tests/test-time-server.nix` (three VMs: reference, server, client), `tests/test-time-server-config.nix` (the real hosts and the assertions).
- Pi runbook: [rpi3-dns.md](./rpi3-dns.md).
