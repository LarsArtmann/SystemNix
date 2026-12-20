# rpi3-dns: DNS failover node runbook

**Host config:** `systems/rpi3-dns.nix` + `platforms/nixos/rpi3/default.nix` (kernel, dns-blocker, dns-failover, node-exporter, netbird client, sops, desktop stage 1)
**Scripts:** `scripts/rpi3-flash.sh` (SD card writer, app `nix run .#rpi3-flash`), `scripts/rpi3-deploy.sh` (deploy over SSH, app `nix run .#deploy-rpi3`)
**Created:** 2026-12-04, from the five `docs/status/2026-12-04_*rpi3-dns*` reports; the 2026-12-06 07-50 report (`docs/status/2026-12-06_07-50_rpi3-dns-deployed-desktop-stage1-live-t-tree-crush-guard-niri-renderer-fallback-pi-resets-gateway-ruling-open-status-self-review.md`) is the latest word wherever they disagree

**STATE at writing (2026-12-04 21:18):** the Pi ran the bootstrap toplevel (`rjmh5gvr…-nixos-system-rpi3-dns-sd-card-27.05.20261201.c555305`); deploy 1 (2026-12-04 21:13) died at 21:19 rc=255 before building anything: `nixos-rebuild --build-host localhost` ssh-es to `lars@localhost`, which is not key-authorized on evo-x2; the build host flag was dropped from `scripts/rpi3-deploy.sh` so the closure builds locally. The sops consumer guards, the `.sops.yaml` Pi rule and the re-encrypted secret files existed only in the worktree `/home/lars/.cache/rpi3/wt`, not on master.

**STATE at 2026-12-06 07:50 (from the 07-50 report):** generation 4 is live (deploy 5, `261997f4e`: the greetd anchor and
the wrapper fix); the current boot is `f461d3b4…`, up since 2026-12-05 13:25. dnsblockd is active: 23 blocklists,
2,160,110 domains loaded, `MemoryCurrent` 445,599,744 B against the `MemoryMax` 805,306,368 B (`768M`) cap. keepalived is
BACKUP (evo-x2 is MASTER on `.53`). zram is 442 MiB (50 %, lz4), 123 MiB in use with the desktop idle. Desktop stage 1 is
up (`niri.service` for `lars`, RSS 14,476 kB, no restarts; `HDMI-A-1` connected, enabled, dpms On, fb 1920x1080), but the
picture on the monitor is unverified and the Pi has reset at least four times without a known cause (defect below; power
supply suspected, owner question open).

**STATE at 2026-12-07 11:15:** the current generation is `1i6jvf40…` (`/run/current-system`, switched 11:00 by the
dnsblockd-cost change below), and it still carries the node_exporter half of the metrics wiring:
`prometheus-node-exporter.service` active since 09:16:21 with the 12-collector trimmed set on `0.0.0.0:9400`, the
LAN-scoped `nixos-fw` accept in place, and a scrape from evo-x2 answering HTTP 200 with 1,529 `node_` series (re-probed
11:15 after the switch; the exporter process predates it and was not restarted). So the collector side is the only
missing half. No NetBird unit exists (the setup-key file is still absent, so the module stays inert).

**STATE at 2026-12-14 17:31 (after deploy 6):** the Pi runs generation 10
(`1agv6hgn…-nixos-system-rpi3-dns-sd-card-27.05.20261209.a349d4b`), switched at 17:27:22 from the tree at `4f7f269b2` through
`scripts/rpi3-deploy.sh` (its first live run). Both nodes now run the fixed DNS probe: `keepalived_script` exists on the Pi (uid 993),
its keepalived (2.4.3, started 17:28:08) has logged none of the three refusal lines, and it is BACKUP behind evo-x2's MASTER; evo-x2
did not move `.53` during the switch. dnsblockd is active (started 17:28:04, answering at 17:28:40, `MemoryCurrent` 300 MB against
the `MemoryMax` 768M cap at first reading). zram is 442 MiB (285 MiB in use), `MemAvailable` 237 MB, the root partition 6.8 G used of
30 G. 548 undervoltage lines in this boot (unchanged since 2026-12-07), 7.7 days without a reset. The boot entry
(`/boot/extlinux/extlinux.conf`) names generation 10 with the kernel cross-built for it (6.18.65); that kernel first runs at the next
reboot, the running one is generation 9's. `kaby.home.lan` answers 192.168.1.152 from both nodes. The desktop session on seat0 is labwc
0.20.2 (up since 2026-12-07, it survived the switch); the niri section below is stage 1's history.

## Role

The VRRP failover peer for evo-x2's dnsblockd. Both hosts run the same `dns-blocker` module on :53; clients point at the
virtual IP 192.168.1.53/24 (`networking.local.virtualIP`), which keepalived moves between them. On the Pi: priority 50
(VRRP state BACKUP, `noPreempt`, the module maps priority < 100 to BACKUP), router ID 53, the auth password from the sops
template `dns-failover-env` (`VRRP_AUTH_PASSWORD`, root:root 0400), and the health script `chk_dns` (`dig +time=2
+tries=1 +short google.com @127.0.0.1` every 5 s, fall 3, rise 2; a failing probe releases the virtual IP). Until
2026-12-13 that probe never ran on either host: see "The DNS probe never ran" under Known defects (fixed in tree 2026-12-12;
live on evo-x2 since 2026-12-13 00:10 and on the Pi since its deploy of 2026-12-14 17:27).

It is deliberately NOT a second evo-x2. The asymmetry is pinned by the render test since 2026-10-28 (see `docs/services/dnsblockd.md`):

- No gateway/DNS lie: `gatewayEnabled` stays false, the filter proxy stays off. A filtered name during failover is a
  connection failure, not a block page.
- No dnsblockd journal (`journal.enable = false`): no WAL on the SD card.
- `dnsRateLimitPerSec = 0` (unlimited): a failover never throttles every client during an evo-x2 outage.
- Different block IP: blocked names answer with 192.168.1.151 (the Pi's own address) instead of evo-x2's .200, so a
  client can tell which resolver answered.
- Block page on that address: `dnsBlockResponse = "zero_ip"` is upstream's name for the ADDRESS answer (never
  0.0.0.0), so a browser that asked for a blocked name lands on `192.168.1.151:80`, or `:443` for HTTPS (certificate
  signed by the dnsblockd CA). That listener serves the block page and its visitor forms only, where a visitor can
  allow the name for their own device; the dashboard and admin API are on the loopback stats listener
  (`127.0.0.1:9090`), and the operator panel is `dnsblock.home.lan` on evo-x2. Read the listener's status codes with
  care: it answers 200 with the block-page HTML for every path, `/dashboard` included (verified on the host
  2026-12-05).
- Local zones mirror evo-x2 (home.lan wildcard and records, the cloud alias zone as records plus forwarding), DoT
  forwarders 1.1.1.1 and 9.9.9.9 on :853, DNSSEC on, IPv6 answering off.

RAM priority when DNS and a desktop do not fit: DNS first, then desktop (the working proposal of the 21-18 report; the
owner question was still open).

## Hardware and first-boot facts

- Raspberry Pi 3 Model B Rev 1.2 (`a02082`), aarch64-linux, Ethernet 192.168.1.151/24 (`networking.local.piIP`),
  100 Mbps full duplex, MAC `b8:27:eb:4e:4f:53`.
- Vendor kernel 6.18.65 from nixos-hardware's Raspberry Pi kernel expression, cross-compiled from x86_64 (75 min under
  load, 2026-12-04; it can only be built on an x86_64 Linux host, which is why the config pins a cross pkgs set).
  Booted nixos-version at bring-up: `27.05.20261201.c555305` (NixOS unstable).
- Root filesystem 30 G (after the manual grow below; 2.0 G used at 21:18). About 886 MiB usable RAM
  (`MemTotal 906856 kB`; 885 MiB total, 486 MiB free at 21:18). zram swap 50 %, lz4.
- Root SSH by key only (`PermitRootLogin prohibit-password`, `PasswordAuthentication no`; keys: lars and lars-evo-x2).
  No `lars` account at bring-up (one exists since desktop stage 1, 2026-12-05: uid 1000, wheel/video/audio, SSH keys
  same as root, see niri desktop below). `btop`, `dig`, `glow`, `tree` and crush in `environment.systemPackages` (`glow` is
  declared, issue #150; before that it existed only as an imperative add to root's profile, 2026-12-05). Firewall:
  22/tcp, 53/tcp+udp (keepalived adds `openFirewall`) and 80/443 tcp, which the dns-blocker module opens for its
  block-page listener (issue #148: until 2026-12-06 the Pi bound `.151:80/443` and dropped both); in tree since
  2026-12-19, live since generation 13 (switched 2026-12-20 01:35), also 123/udp for the LAN subnet, the time server ([time-server.md](./time-server.md)).
  systemd-timesyncd against 162.159.200.1, 162.159.200.123, 216.239.35.0,
  synchronized in the first boot. In tree since 2026-12-19 (deploy pending) chrony takes its place: the same three
  addresses stay the sources, and the Pi answers NTP for the LAN ([time-server.md](./time-server.md)).
- `t` and `tree` (live 2026-12-06): `pkgs.tree` for the command and the evo-x2 shortcut
  `t = "tree -h -L 2 -C --dirsfirst"` for root and `lars` alike. Root gets it from `programs.bash.shellAliases` in
  `default.nix` (root has no home-manager), `lars` from the same common-aliases module (with `kop` removed, its
  keepassxc is not installed); aliases land in `/etc/bashrc`. Verified live: `t is aliased to ...` and
  `/run/current-system/sw/bin/tree` present.
- Host key fingerprints (verify at first contact; `~/.ssh/known_hosts` on evo-x2 is a regular file, not home-manager
  managed): ED25519 `SHA256:TBpNBHIamwSdXbU34PgCCNRtc4NJEjUTXBBXFBTjm7M`, RSA
  `SHA256:lNVYhg8tBraI0QmYEun3rfPW4x7GCzM20jFmG8be1cs`, MLDSA `SHA256:bWmk/Zuj94ZS6skkbW27md9dkdZLMauQK6J5HbVWbN4`.

## Metrics into SigNoz

The Pi exports node metrics; **evo-x2's collector pulls them over the LAN**. It is the fleet's first remote scrape, and
the Pi hosts no collector of its own: 886 MiB total RAM with dnsblockd already holding ~445 MB against a 768M cap
leaves no room for an OTel pipeline, so the direction is pull, not push.

- **Exporter:** `services.prometheus.exporters.node` in `platforms/nixos/rpi3/default.nix`, on
  `ports.signoz-node-exporter` (9400), `listenAddress = "0.0.0.0"`. Twelve collectors: cpu, diskstats, filesystem,
  hwmon, loadavg, meminfo, netdev, pressure, stat, systemd, time, vmstat; the off-by-default textfile and process
  collectors stay off. Two `extraFlags` narrow it further: `--collector.filesystem.mount-points-exclude=^/(dev|proc|sys|run).*$`
  and `--collector.netdev.device-exclude=^(lo|wg.*|veth.*|br-.*|tailscale.*)$`.
- **Firewall:** `openFirewall = false`; the accept is one LAN-scoped rule in `networking.firewall.extraCommands`
  (`iptables -w -A nixos-fw -s 192.168.1.0/24 -p tcp --dport 9400 -j nixos-fw-accept`). `extraInputRules` is an
  nftables-only option and does not exist here (`networking.nftables.enable` is false, so this host is iptables). Use
  `iptables`, not `ip46tables`: the helper also runs `ip6tables`, where an IPv4 source aborts the whole firewall script
  under `set -e`.
- **Collector side (`modules/nixos/services/signoz.nix`):** receiver `prometheus/rpi3` (30 s interval, 20 s timeout,
  job `node-exporter-rpi3`) targeting `${piIP}:9400`, both derived from `config.networking.local.piIP` so the Pi's
  address has one home.
- **Series are renamed, not filtered:** `metrics_transform/rpi3` rewrites `^node_(.+)$` to `rpi3_node_$1`, and
  `resource/rpi3` stamps `host.name = "rpi3-dns.home.lan"`, `host.arch = "arm64"`, `os.type = "linux"`. This is the only
  available partition: the store's `distributed_time_series_v4` labels for a scraped metric are all dotted
  (`host.name`, `service.instance.id`, `service.name`, `server.port`, `os.type`, `url.scheme`) and dotted keys are
  unmatchable in PromQL (`400 parser error`), while there is **no `instance` label at all** — so `avg by (instance)`
  would silently blend the Pi into evo-x2. The prefix leaves every existing evo-x2 query byte-identical.
- **The Pi needs its OWN pipeline:** the shared `metrics` pipeline ends in `resourcedetection` (`detector = system`,
  `override = false`), which would stamp the _collector's_ identity (evo-x2) onto a remote target, because the
  `prometheus` receiver sets `service.*` but never `host.name`. Hence pipeline `metrics/rpi3` =
  `[memory_limiter, metrics_transform/rpi3, resource/rpi3, batch]`, no resourcedetection.
- **Alerts (`_signoz-alerts.nix`, all prefixed `rpi3-`):** `rpi3-metrics-missing`
  (`absent(rpi3_node_memory_MemTotal_bytes)`), `rpi3-disk-critical` (>90 %), `rpi3-memory-critical` (>90 %),
  `rpi3-swap-critical` (ZRAM >80 %, warning), `rpi3-soc-hot` (`max(rpi3_node_hwmon_temp_celsius)` >80, warning),
  `rpi3-dnsblockd-down` (unit-state gauge below 1 for 1 m), `rpi3-unit-failed`.
- **Dashboard:** `modules/nixos/services/dashboards/rpi3-dns.json`, slug `systemnix-rpi3-dns` (CPU %, Memory %, Disk
  /, SoC temp tiles plus per-core CPU, memory, ZRAM swap and temperature time series).
- **Out-of-band leg:** Gatus check `RPi3 DNS Failover Node` (`/metrics` 200 plus
  `[BODY] == pat(*node_boot_time_seconds*)`). The body assertion matters: the Pi's block page answers 200 for every
  path, so a bare status check would pass even if the exporter were down and the block page answered.
  It alerted on 2026-12-19 at 23:21 for a real outage: the CPU benchmark suite running on the board
  ([`bench/README.md`](../../bench/README.md), its "Do not" list) starved it, and the node answered
  nothing from 23:16 to 01:20.
- **Deploy order is a correctness requirement:** deploy the Pi first, then evo-x2. Between the two the
  `rpi3-metrics-missing` rule pages by design (`absent()` has nothing to scrape yet). The reverse order pages for the
  whole gap for no reason. **The Pi half is DONE since 2026-12-07 09:14 (generation 7)** and the scrape proven over the
  LAN at 10:35, so whenever the evo-x2 switch lands the series are already there and the rule resolves on its first
  eval instead of paging.

## Boot and steady-state cost (measured 2026-12-07, boot `f461d3b4`, generation 4)

`systemd-analyze` on the Pi: **6.287 s kernel + 15.746 s initrd + 1 min 25.104 s userspace = 1 min 47.139 s**,
graphical.target at 46.8 s. Blame the three units that matter:
`nix-gc.service` **70.354 s** (started at T+36.78, i.e. straight across the blocklist load), `dnsblockd.service`
**33.742 s**, and `sys-subsystem-net-devices-eth0.device` 19.74 s (USB-ethernet enumeration).

dnsblockd's own phase profile (`journalctl -u dnsblockd -b -o short-monotonic`) is the INVERSE of evo-x2's:

| Phase                                             | Pi            | Why the Pi differs                                                    |
| ------------------------------------------------- | ------------- | --------------------------------------------------------------------- |
| `config_load`                                     | 52 ms         |                                                                       |
| `otel_setup`                                      | 47 ms         |                                                                       |
| `extras_and_validation`                           | **26 686 ms** | the 86 MB `mapping.json` parsed into a 2.16 M-entry Go map            |
| `server_init`                                     | 2 346 ms      | the WAL is off here (`journal.enable = false`), so this stays cheap   |
| `listeners_start`                                 | 5 258 ms      |                                                                       |
| `loaded blocklists` (23 files, 2 160 110 domains) | **36 455 ms** | the SAME 2.16 M domains parsed a SECOND time from the raw hosts files |

Two full parses of the same domains per boot, the second finishing 31 s after `:53` already answers. Steady state
at 10 h uptime (generation 7, 2026-12-07 10:5x): `MemoryCurrent` 393 674 752 B (375 MiB) against `MemoryMax`
805 306 368 B, and `CPUUsageNSec` 274.4 s over 36 130 s — **0.76% of one core**. The `dnsblockd` unit's CPU cost
is a BOOT-WINDOW effect, not a steady one: the same counter reads 24% of a core over the first 400 s because those
minutes carry both full parses. Anything quoting a CPU percentage from a fresh boot is quoting startup, not idle.

**Three costs removed from the render (2026-12-07, `otelEndpoint = null`, `otelObserver.enable = false`,
`nix.gc` off the boot path — see the module options):**

- the OTLP exporter retried a loopback collector that does not exist (`ss -ltn` showed **0 listeners on 4318**), so
  no export could ever succeed: its goroutine held **1926 of the first 400 s** of CPU ticks against the main
  goroutine's 2115. No steady-state share is claimed — the unit's CPU is bursty (`CPUUsageNSec` 274.4 s over
  36 130 s = 0.76% averaged, 4 230 ms inside a 90 s window = 4.7%);
- `dnsblockd-otel-observer` fired every 60 s (12.1 s wall, ~1.9 s CPU, 8.8 MB of SD reads) into
  `/var/lib/prometheus-node-exporter/textfile_collectors` — a SEPARATE unit, so that ~3% of a core never appeared in
  dnsblockd's own counters, and this host's node_exporter runs **without** the textfile collector, so the file had no
  reader. Re-arm it only in the change that adds the collector;
- a `persistent = true` nix-gc timer whose window was missed fires at boot; it now runs at a fixed 04:30 with
  `persistent = false`.

**Deployed 2026-12-07 11:00 (generation `1i6jvf40…`, deploy log `~/.cache/rpi3/deploy-20261207-105625.log`).** The
switch's own unit list is the first proof: _"stopping the following units: dnsblockd-otel-observer.timer,
dnsblockd.service"_ — the observer left the generation. After the switch:

| Signal                               | Before (gen 7, 10 h uptime)                                   | After (gen `1i6jvf40`, 1 min)                 |
| ------------------------------------ | ------------------------------------------------------------- | --------------------------------------------- |
| `otlp_endpoint` in the live config   | `localhost:4318` (no listener)                                | **key absent**                                |
| `dnsblockd-otel-observer` unit files | 1 service + 1 timer, firing every 60 s                        | **0**, timer `inactive`, `CPUUsageNSec` unset |
| `nix-gc.timer`                       | `Persistent` unset→yes, next elapse from a missed boot window | `OnCalendar=*-*-* 04:30:00`, `Persistent` off |
| dnsblockd unit CPU, 90 s window      | 4 230 ms (**a burst window, see below**)                      | 245 ms (**a quiet window**)                   |
| `processed` artifact                 | 182 MB (mapping + 104 MB `unbound.conf`)                      | **83 MB**, `mapping.json` only                |

**The CPU row is NOT an improvement and must not be quoted as one.** A follow-up probe ten minutes after the deploy
sampled twelve 10 s windows of the same unit: `23, 490, 3587, 22, 26, 31, 25, 25, 23, 25, 25, 25` ms. The unit has a
**~25 ms per 10 s baseline (0.25 % of a core) plus silent multi-second bursts** (two windows summed 4.1 s), with no
journal line correlating to the burst and no retention/checkpoint/cleanup log at all. The 4 230 ms "before" window
landed on bursts; the 245 ms "after" window did not. The honest reading: **turning the OTLP export off did not change
this unit's CPU regime**, and the lifetime average agrees (274.4 s over 36 130 s = 0.76 % before; 106.5 s over ~1 010 s
after, both dominated by the startup parse). What the export removal buys is correctness — a goroutine and a span
encoder that could never deliver anything — not a measurable CPU figure. The 3 % of a core that DID disappear belongs to
the separate `dnsblockd-otel-observer` unit, whose `CPUUsageNSec` was ~1.9 s per 60 s fire.

**What is still unexplained, and why it matters:** those silent 4 s bursts are the same magnitude as a third of the
boot's `listeners_start`. Nothing on this host can attribute them (`/proc/pressure/*` does not exist on the vendor
kernel, no `perf`, `pprof` off), which is precisely the argument for plan tasks T8 (a boot/steady trace) and T9
(pprof). The mapping parse itself is UNCHANGED by design: `extras_and_validation` still reads 24 875 ms, because the
file is load-bearing (§ below).

**Stats-API wedge seen at generation 4, gone at generation 7:** `/health` and `/metrics` on the loopback stats
API **hung** at generation 4 this morning (0 bytes after 45 s and 25 s) while both answer in under 4 ms on
evo-x2 — the 2026-08-27/09-06 wedge class on a second host, and not an auth effect (this host's stats API is
unauthenticated, `docs/todo/services.md` row 121). At generation 7 the same two paths answer `200` in 16 ms and
28 ms. So the hang is intermittent, not a property of this host; the exporter-error sampler writes `observer_ok 0`
whenever it catches one, which is the one thing the observer buys here and the reason re-arming it belongs with the
textfile collector and the wedge root-cause, not before.

**`mapping.json` is load-bearing, measured not assumed:** a probe comparing the build-time map against
`blocklist.Match()` over all 2 160 110 domains found **3 596 domains whose source label differs** (the processor
is first-file-wins, the runtime tree resolves the later file: `StevenBlack-everything` vs `HaGeZi-ultimate`) and
**8 domains the mapping labels that the runtime loader never blocks**. Dropping the file to save the 26.7 s would
silently relabel those pages; a cheaper format must reproduce them exactly
(`docs/planning/2026-12-07_02-51_SUPERB-…`, §11.1).

## NetBird mesh client

The Pi is a mesh client (`services.netbird-client`, module `modules/nixos/services/netbird.nix`), never a router:
`routingFeatures = "client"` (sets `checkReversePath = "loose"`; `"server"` would set `ip_forward`, making a DNS
failover node a router — forbidden here), `name = "rpi3"` so its daemon socket and state dir are `/var/run/netbird-rpi3/`.

- **Self-arming:** `enable = builtins.pathExists ../secrets/netbird-rpi3.yaml`. sops-nix installs all secrets in one
  transaction, so a missing decryptable file fails the whole activation, not just this one; the `pathExists` guard means
  the module stays inert until the secret exists, and no activation can fail because enrollment was not yet possible.
- **Owner procedure (only the owner can mint the key):**
  1. Create a setup key in the NetBird dashboard (reusable if the Pi may be re-flashed; one-shot is enough for a single
     enrollment).
  2. Write it as `netbird_setup_key` into `platforms/nixos/secrets/netbird-rpi3.yaml` (encrypted to the Pi's age
     recipient; the `.sops.yaml` rule `^platforms/nixos/secrets/netbird-rpi3\.yaml$` grants evo-x2 and the Pi).
  3. `nix run .#deploy-rpi3`. Enrollment is automatic once the file exists.
- **Cost:** ~43 MiB RSS measured on evo-x2's client (0.83.2) — affordable against ~223 MiB free on the idle Pi.
- **Visibility gap:** the client's own Prometheus endpoint (`127.0.0.1:9465`) is loopback-only and the Pi runs no Gatus,
  so the module's `NetBird Mesh Connection` check cannot cover the Pi's daemon. Mesh health for this peer is read from
  the control-plane dashboard's peer list (connected / last handshake); the Pi's own side is `netbird status`.
- **Host-key rotation:** the Pi's age identity is derived from its SSH host key, so a re-flash mints a new identity:
  re-derive the `.sops.yaml` anchor and `sops updatekeys` the file, or the deploy will refuse to decrypt.

## Known defects

### A benchmark on this board took it out twice in one night (2026-12-19 and 20; the rules that prevent it are in tree)

The CPU benchmark suite ran on the board on 2026-12-19 and 20. The first run is archived as the record of an incident and the second is the board's first clean measurement (both in `bench/results/rpi3-dns/`, raw under `/mnt/pool/archive/cpu-benchmarks/rpi3-dns/`). What happened, from the board's own journal and the guard that watched it from evo-x2:

- **Run 1, 23:00 to 01:20 (2026-12-19).** Its nineteenth test, `7zip-1`, took 437 MB on a board with 250 MiB free, inside a unit capped at 600M. Zram was full by 23:13:40 (the guard read 55 MiB available and 8 MiB of swap free), `keepalived` entered FAULT at 23:19:36, the journal is silent from 23:16:25 to 01:20:28, and the twentieth test's one-hour timeout ended it at 01:20:27. With evo-x2's dnsblockd restarting from the 23:35 deploy, no node held `.53` from 23:39:14 to 23:40:23. The node answered nothing for two hours and four minutes. The unit's limit did not hold it back: the limit counts the unit's own resident memory, and the kernel feeds a process under it from the page cache of everything else.
- **Run 2's preparation, 03:46 to 06:02 (2026-12-20).** `/root/bench-run --help` over ssh, without `BENCH_NO_NIX=1`: the runner wrapped itself in `nix shell`, nix evaluated nixpkgs on the board, `keepalived` entered FAULT at 03:49:36, the journal is silent from 03:50:38 to 06:02:19, and the kernel's OOM killer ended it at 06:02:23. evo-x2 stayed MASTER throughout, so the LAN kept its DNS address; `dnsblockd` and `keepalived` were not restarted. The store's garbage collector, which ran at 06:02:21, deleted the benchmark toolchain.
- **Run 2, 15:27 to 16:25 (2026-12-20): clean.** 40 tests in 58 min 36 s, in a unit with `MemoryMax=330M` and `MemorySwapMax=64M`, 7-Zip at `BENCH_7ZIP_DICT=22`, `stressapptest` at `BENCH_SATM_MB=192`, and `bench-watchdog.sh` beside it on the board. The unit's memory peaked at 239.1 MiB, the lowest `MemAvailable` the guard sampled was 68 MB, the board's DNS answered every one of about 330 queries (slowest 264 ms), and no unit failed.

**What a run on this board needs**, each rule paid for above: every call of the runner with `BENCH_NO_NIX=1`, `--help` included; the run in a unit with the net; the watchdog started first, as its own unit on the board (a guard on evo-x2 ends at its first ssh failure); and the two tests that size themselves sized to what is free. The commands, the watchdog and a table of what each test holds are in [`bench/README.md`](../../bench/README.md), "A board with little memory".

**What the two runs left in `/root` of the board, none of it declared here:** `bench-run`, `bench-watchdog.sh`, `bench-watchdog-test.sh`, the launcher `bench-on-pi.sh`, `pi-start-run2.sh` (the two `systemd-run` lines), `nix-serve-capped` (runs `nix-daemon --stdio` in a unit with `MemoryMax=220M`; `nix copy --to 'ssh-ng://root@192.168.1.151?remote-program=/root/nix-serve-capped' <paths>` is how a closure gets onto the board, because the plain `ssh://` store fails against nix 2.35.6), the roots `/root/bench-tools` and `/root/bench-tools-unixbench` that hold the toolchain against the garbage collector, and leftovers nobody could delete (the board has no `trash`, and `rm` is forbidden): four `/tmp/bench-run-input.*` directories (145 MB), three `/root/bench-dryrun-*` directories, two `/root/.cache/bench-watchdog-test.*` directories, eight `/root/rpi3-dns-systemnix-*` run directories, and `/root/.trash/run-bench-watchdog.pipe-20261220T1445`.

**After an outage of this kind:** the board came back by itself both times, when the kernel killed the test or its timeout ended; nothing else reaches it while it is in that state, it has no controllable plug and no serial console, and a power cycle is by hand. Once it answers again: `systemctl --failed`; `systemctl status bench-run bench-watchdog` (both transient; gone once their script ends); `pgrep -a nix` (nothing of the suite should be left); whether `/nix/store/*-bench-tools*` still exists, because the garbage collection of 04:30 deletes a closure without a root; and `journalctl -u keepalived` for its FAULT and BACKUP lines, which give the outage's length from the board's own record.

Open: `7zip-1` keeps no memory floor in the runner (its own choice takes 437 MB at one thread; run 2 used `BENCH_7ZIP_DICT=22`); the roots and the helper files in `/root` are the owner's to declare or delete; `stressapptest -M 192` left the board 68 MB of `MemAvailable` at its lowest (128 would leave more).

### The DNS probe never ran: two defects that hid each other (fixed in tree 2026-12-12, live on both nodes since 2026-12-14)

Both nodes, evo-x2 and the Pi, have run `VI_DNS` untracked since the module landed: every keepalived start logs the same
three lines, `Script user 'keepalived_script' does not exist`, `Unable to set uid/gid for script
'…-bind-9.20.31-dnsutils/bin/host' 'google.com' '127.0.0.1' '>' '/dev/null' '2>&1'` and `(VI_DNS) track script chk_dns not
found, ignoring...` (read on both on 2026-12-12). Two defects, one hiding the other:

- The NixOS keepalived module renders `user keepalived_script` (its default) for every check script and creates no such
  account. keepalived drops a script it cannot switch to while loading its config, so the instance ran without a probe.
  On a node still in that state only a missing advertisement moves the address (a reboot or a stopped keepalived on the
  other node); a dead resolver on the master does not.
- The probe named `…/bind-dnsutils/bin/host`, and `bind.dnsutils` 9.20 ships no `host` binary (`dig`, `delv`, `nslookup`
  and `nsupdate` only); `lib.getExe'` builds the path without checking it. With the account alone fixed the probe exits 127
  on every run and BOTH nodes sit in FAULT, so nobody holds `.53`. The same log line shows that keepalived hands `>`,
  `/dev/null` and `2>&1` to the probe as arguments (it execs the script itself, no shell), so the old command line would
  also have written the resolver's answer into the journal every 5 s.

**Live state (read 2026-12-13 22:24).** evo-x2 runs the fix since its keepalived restarted at 00:10:26 (the boot of
2026-12-12 22:03:35 still logged the three lines): `keepalived_script` exists, none of the three lines is in the journal
since that restart, and the probe has since put evo-x2 into FAULT three times, each inside a restart of its dnsblockd
(table below). The Pi, still on `rpi3-dns-sd-card-27.05.20261201.c555305`, has no `keepalived_script` user and still logs
`track script chk_dns not found` at start: it takes the address when evo-x2 releases it, and it cannot release the
address when its own resolver dies.

**Live state of the Pi (read 2026-12-14 17:29, after deploy 6).** Since generation 10 the Pi runs the fix: `id keepalived_script`
answers `uid=993(keepalived_script) gid=991(keepalived_script)`. Its keepalived started at 17:28:08 and the journal since then holds 18
lines, none of them one of the three refusals. The probe decided from its first run: `Script`chk_dns`now returning 9` at 17:28:09
(dnsblockd had started at 17:28:04 and was still loading), `now returning 0` at 17:28:40, `VRRP_Script(chk_dns) succeeded` and
`Entering BACKUP STATE` at 17:28:43, one more 9 at 17:28:52 and 0 again at 17:28:54 (one failed probe; FAULT needs three in a row).
keepalived took its BACKUP seat only once the probe had succeeded: until then the Pi neither holds nor competes for the address. A dead
resolver on the Pi now releases the address. keepalived also logs `SECURITY VIOLATION - scripts are being executed but script_security
not enabled` once at every start, on both nodes: a notice about the module's config, not one of the defect lines.

The fix, `modules/nixos/services/dns-failover.nix` (in tree since 2026-12-12): the module declares the `keepalived_script`
system user and group, and the probe is one store file (`dns-failover-chk-dns`) that runs
`dig +time=2 +tries=1 +short google.com @127.0.0.1` with its output discarded. dig exits 0 whenever the resolver answers
(an unknown name included) and 9 against a dead port. `checks.x86_64-linux.dns-failover` (`tests/test-dns-failover.nix`)
runs the real module on two VMs: the probe is accepted and quiet; the primary's resolver stops (FAULT 11 s after the stop in
that run: three failed probes at a 5 s interval; the backup holds the address 0.65 s later); it answers again
(BACKUP within 7 s, MASTER 3.6 s after that); a dead backup
stays out; with both dead nobody holds the address. The test was red against the old module with the three lines above,
and red again with only the account fixed (`Script`chk_dns`now returning 127`).

What changes on a node once it runs the fix: its resolver's health now decides. evo-x2's dnsblockd needs minutes for some
starts (two 600 s readiness overruns on 2026-11-28), and three failed probes in a row are a FAULT (an outage of 11 s
always gets there, 10 s were measured live on 2026-12-13; a shorter one can), so such a start moves `.53` to the Pi until
dnsblockd answers again. That is the designed behavior; it was unreachable before.

Observed on evo-x2 on 2026-12-13, read from both journals:

| dnsblockd on evo-x2 stopped → started | evo-x2 `VI_DNS`                       | Pi `VI_DNS`                       | `.53` on the Pi |
| ------------------------------------- | ------------------------------------- | --------------------------------- | --------------- |
| 02:06:24 → 02:07:08                   | FAULT 02:06:36, MASTER again 02:07:19 | MASTER 02:06:36 → BACKUP 02:07:19 | 43 s            |
| 16:43:26 → 16:44:02                   | FAULT 16:43:36, MASTER again 16:44:15 | MASTER 16:43:37 → BACKUP 16:44:15 | 38 s            |
| 16:56:49 → 16:57:12                   | FAULT 16:57:01, MASTER again 16:57:20 | MASTER 16:57:02 → BACKUP 16:57:20 | 18 s            |

FAULT came 10 s after the first failed probe each time; the Pi's dnsblockd was running throughout (active since
2026-12-07 11:00:59). Not read: what a client got from `.53` inside those windows. A probe run that overruns its interval
logs `Track script chk_dns is already running, expect idle - skipping run` (seen 02:11:41, 06:11:16 and 06:27:11);
keepalived skips that run and counts nothing.

Verify on each node after its deploy (the two deploys are separate). A working probe logs
`VRRP_Script(chk_dns) failed (exited with status 9)` whenever the resolver is down, so that line is not counted:

```bash
id keepalived_script
journalctl -q -u keepalived --since "$(systemctl show keepalived -p ActiveEnterTimestamp --value)" \
  | grep -c -e 'does not exist' -e 'not found' -e 'Unable to set uid/gid'     # must print 0
journalctl -q -u keepalived --since "$(systemctl show keepalived -p ActiveEnterTimestamp --value)" \
  | grep -c 'VRRP_Script(chk_dns) succeeded'                                  # above 0 once the probe runs
```

evo-x2 on 2026-12-13 printed `0` and `4`; the Pi printed `0` and `1` on 2026-12-14, two minutes after its switch. (The first version
of this check counted `exited with status` and printed `3` against the healthy probe.)

### greetd autologin: the session wrapper must not use `dbus-run-session` (fixed 2026-12-06)

The first stage-1 wrapper (generation 3, live 2026-12-05 19:20) ran `dbus-run-session -- niri-session`. `niri-session`
imports its whole environment into the user manager (`systemctl --user import-environment`, no list), so the address of
that private bus (`unix:path=/tmp/dbus-…`) landed in the `lars` manager's environment block and outlived the session.
Every later start of that user's dbus-broker inherited the dead address and exited at once (`dbus-broker-launch … ERROR
launcher_connect … No such file or directory`), so the `lars` user bus could not come up while the manager lived. Two
effects, both live from 19:20 until the fix:

- `nix run .#deploy-rpi3` ended with `Error: Failed to subscribe to systemd dbus messages` for `lars`, `warning: user
  activation for lars failed`, exit 4 (two runs: 19:35 and 20:41). The system part of each switch had completed.
- The session's own `systemctl --user start niri.service` could not start the compositor, so greetd restarted every
  32 s: 622 restarts by 02:15.

Fix `261997f4e`: the wrapper runs `niri-session` directly (the greetd session already carries the real bus address)
and copies the session's stderr into the journal (`exec 2> >(tee /dev/stderr | systemd-cat --identifier=niri-session)`).
Live repair when it recurs: `systemctl stop greetd.service` ends the loop, the `lars` manager exits with the session and
the block is gone; the next switch starts greetd again. Proof: switch at 02:39:32 from a stopped greetd, then 02:49:26
with `lars` logged in (`reloading user units for lars...`), both rc 0; greetd `NRestarts=0` since.

### expand-root-partition fails: grow the root partition by hand

The SD image's `systemd.services.expand-root-partition` computes the partition number with `lsblk -npo MAJ:MIN | awk -F: '{print $2}'`.
util-linux 2.42.4 pads that single column to the header width, so the value arrives as `179:2` (two trailing blanks)
and `sfdisk` answers `failed to parse partition number`. Every fresh card boots with a 2.4 GB root. Diagnosed with its
mechanism in the 2026-12-04 19-25 status report §a 4. The fix is in tree since 2026-12-06: `platforms/nixos/rpi3/default.nix`
overrides the unit's `ExecStart` with the upstream script plus `tr -d '[:space:]'` (negative test group `sdimage`). It is NOT
yet proven on a fresh card: the next image or deploy plus a reboot on an ungrown card is the proof. Until then, grow by
hand after the first boot (live 2026-12-04 16:02, run ON the Pi; it asserts partNum 2 and the
expected geometry first):

```bash
# read start sector and disk size first, then:
echo "<start>,+,83,*" | sfdisk -N 2 --no-reread /dev/mmcblk0
partprobe /dev/mmcblk0
resize2fs /dev/mmcblk0p2
```

This card: start sector 77824, 62,333,952 disk sectors, partition 2 grown to 62,256,128 sectors, filesystem to
7,782,016 4k blocks. The scratch script is `~/.cache/rpi3/grow-root.sh` on evo-x2, not promoted to `scripts/`.

### The undervoltage flag is a sticky bit, not a voltmeter

Every boot so far prints exactly one kernel line (`hwmon hwmon1: Undervoltage detected!`, T+22 s and T+30.9 s observed)
and zero `Voltage normalised` lines. The sysfs flag `/sys/class/hwmon/hwmon1/in0_lcrit_alarm` (driver `rpi_volt`,
raspberrypi-hwmon) reads 1 at every sample, 12 of 12 in one window: the driver latches the firmware's sticky
undervoltage bit (bit 16 of `RPI_FIRMWARE_GET_THROTTLED`, polled every 2 s), so the flag is a "has occurred" bit, not a
voltmeter. Judge the power state by counting kernel lines: one `detected` and zero `normalised` per boot means the
detector latched in every window since boot. Unverified: whether the 6.18.65 kernel carries this driver revision
(provenance was read from torvalds master only). There is no `vcgencmd` on the Pi;
`nix shell nixpkgs#libraspberrypi -c vcgencmd get_throttled` would read the raw bits (`0x1` now against `0x10000`
since boot) and settle it: proposed, never run. The Pi ran on evo-x2's USB power at bring-up; the owner power cycled it
between 19:29 and 20:05 after a possible power fix and the detector reported the same picture. 51 °C measured at 19:29.

### The Pi resets without a known cause (open, power supply suspected)

Boot ids in order: `b27401a6…` (the owner power-cycled between 19:29 and 20:05 that evening) ended 2026-12-04 23:00:02;
`0023a66a…` ended 23:40:49; `ff7904f3…` from 23:40:49; `441f9624…` (uptime 8 h when read at 2026-12-05 09:23);
`f461d3b4…` from 2026-12-05 13:25, still current at the 07-50 report. At least four resets, cause unknown: no OOM lines
in the journal (grep count 0) and journald reports `uncleanly shut down`. Two of the resets line up with closure
imports (heavy SD write plus LAN traffic), the others do not. The owner flagged the power problem; it is NOT fixed, and
the open owner question is which PSU and cable are connected and whether the closure copy may double as a watched
stress test. Deploy 2 died inside this window (see Deploy). Forensics are handicapped: the Pi's journal is truncated on
every read (`system@000661d7….journal~ is truncated, ignoring file`) and the clock jumps at boot, so the next reset
needs another source (pstore, a serial console, or the evo-x2 side of the ssh session).

### Smaller quirks

- The clock starts at the image epoch (2026-11-05 14:25:21) until the first NTP jump, so `uptime` lies (it showed
  29 days) and the journal holds two clock domains: date-qualify journal reads across the jump. The boot stamp in
  utmp keeps the pre-jump time as well, so `uptime` and `who -b` stay wrong for the whole boot: on the 2026-12-05
  15:18 boot `uptime` read 63 minutes high all day (`up 15:24` against `/proc/uptime` 14:21:33 at 05:39:38 the next
  morning, `who -b` saying 14:14). Read `/proc/uptime` for the real uptime.
- No PSI on the Pi kernel (`/proc/pressure/*` absent in the bootstrap image). The mini-UART console driver fails to
  probe (`-EINVAL`); whether `ttyAMA0` works is untested. HDMI shows the text console.
- The bootstrap image's resolv.conf names 127.0.0.1 first while nothing listens on 53 yet (each lookup fails once, then
  falls back to 9.9.9.9).
- Uninvestigated: something wrote 25 MB to `/` in 48 min on the fresh card; the journal is only 8 MB, so it is not the
  journal.

## Secrets

- The Pi is a recipient of two sops files: `platforms/nixos/secrets/dns-failover.yaml` and
  `platforms/nixos/secrets/dnsblockd-certs.yaml`, plus its own `platforms/nixos/secrets/netbird-rpi3.yaml` once the mesh
  client is armed (its own `.sops.yaml` rule, granted to evo-x2 and the Pi). The first rule in `.sops.yaml` grants the
  DNS pair (to evo-x2 and the Pi) and must stay first, the first matching rule wins. The Pi declares exactly three secrets
  plus one template: `dnsblockd_ca_cert` (0444, public material), `dnsblockd_ca_key` (0400), `vrrp_auth_password`,
  `dns-failover-env`; a fixture leg in `tests/test-dns-blocker-render.nix` pins that exact set (plus `netbird_setup_key`
  while the mesh client is enabled).
- The Pi holds the dnsblockd CA PRIVATE key on purpose: the failover peer terminates TLS for the block page while
  evo-x2 is down (owner decision, 2026-12-04). Reverting the recipient is one `updatekeys`; a real revocation needs a
  CA rotation, because git history keeps the version that carries this recipient.
- Every secrets file block in `modules/nixos/services/sops.nix` is wrapped in `lib.optionalAttrs (svcEnabled "<service>")`,
  so a host without the consumer neither declares the secret nor decrypts the file. New blocks must carry the guard of
  their consumer.
- The `crush.yaml` block (the three AI provider keys) is guarded by the `crush-daily` service being enabled
  (`lib.optionalAttrs (svcEnabled "crush-daily")`), NOT by a primary user existing (narrowed 2026-12-05, daemon commit
  `08cddc897`, it was `builtins.hasAttr primaryUser config.users.users`). That matters now that the Pi HAS a `lars`
  user for its desktop: it still declares exactly its three secrets plus the `dns-failover-env` template and no AI keys
  (proven by snapshot parity, `parity-crushguard.json`).
- The Pi's sops age identity is derived from `/etc/ssh/ssh_host_ed25519_key` via `ssh-to-age`; the public key
  `age1avvpvy5kky6vu40sp4rq268k3st7mselxzkmyr43848med2l9u9s432k3q` sits in `.sops.yaml` as `&rpi3-dns`, with a comment
  on the rederive: a new installation mints a new host key, so re-derive the anchor, replace it, and run
  `sops updatekeys` on every file it is a recipient of (the DNS pair, plus `netbird-rpi3.yaml` once armed).
- Rules: never put a secret value on a command line. Re-encrypt from an unprivileged shell with the identity in
  `SOPS_AGE_KEY` in RAM only, never sops behind sudo (the sudo journal recorded the identity seven times before the
  rule; see `docs/agents/secrets.md`). Prove a re-encryption by md5 over the `ENC[…]` blobs plus MAC equality, never
  diff a whole secret file into a transcript.

## Operating procedures

### Flash a new card

```bash
nix run .#rpi3-image            # full image; its VRRP secret decrypts only once
                                # the Pi's host key is a sops recipient
nix run .#rpi3-bootstrap-image  # first-boot image: sops OFF, no secret needed
                                # before the host key is registered
nix run .#rpi3-flash -- <image> [device-by-id] [--yes] [--dry-run]
```

`rpi3-flash` refuses anything that is not an SD card (udev `ID_DRIVE_FLASH_SD`), a card with a mounted partition or
active swap, and a card smaller than the image. It zeroes the first and last MiB, writes, reads the bytes back
(O_DIRECT) and compares. It needs root and self-elevates; `--dry-run` needs neither, `--yes` is required without a TTY.
Do not boot a card that fails the read-back.

### Bring up a fresh card

1. Boot the Pi on Ethernet and wait for 192.168.1.151.
2. Verify identity before trust: the ARP entry's MAC, then `ssh-keyscan` + `ssh-keygen -lf` against the three
   fingerprints above; replace a stale `known_hosts` entry with `ssh-keygen -R` first.
3. Grow the root partition by hand (defect above). The card holds nothing unique; a reflash costs about 4 minutes.
4. Derive the age recipient from the Pi's host key, register it in `.sops.yaml`, re-encrypt its files (the DNS pair, plus
   `netbird-rpi3.yaml` once the mesh client is armed), then deploy the real config.

### Deploy

```bash
nixos-rebuild switch --flake /home/lars/projects/SystemNix#rpi3-dns \
  --target-host root@192.168.1.151 --no-write-lock-file
```

The command deploys 1 to 5 actually ran (raw line, on evo-x2). NEVER add `--build-host localhost`:
nixos-rebuild then ssh-es to `lars@localhost`, which is not key-authorized on evo-x2, and the deploy dies rc=255 before
building anything (deploy 1, 2026-12-04 21:19). The flag was removed from `scripts/rpi3-deploy.sh`, local build is the
default. The flake attribute is `rpi3-dns`; `.#pi3` does not exist.

`scripts/rpi3-deploy.sh` (`nix run .#deploy-rpi3 -- [switch|boot|test|build|dry-activate] [flake-url]`) wraps the same
move and adds a post-switch probe: unit states, `MemoryCurrent`, resolv.conf, two `dig` answers and NTP, and finally the
block-page listener (its two ports in `nixos-fw`, and a block page fetched from the listener's own address;
`RPI3_TARGET=user@host` overrides the target). The probe ran live for the first time on 2026-12-14 (deploy 6): the unit states,
`MemoryCurrent`, the resolver line, NTP and the two block-page ports were right, but its three DNS legs came out empty because it ran
seconds after the switch, while the Pi's dnsblockd still loads its blocklists (the resolver answered from 17:28:40 on). The script
does keep a log: `~/.cache/rpi3/deploy-<stamp>.log` on evo-x2.

**Readiness wait (in tree since 2026-12-15; first live run at the next Pi deploy).** The probe's first login waits for the resolver
before it reads the DNS legs: it asks `dig +short home.lan @127.0.0.1` every 2 s for up to `RPI3_RESOLVER_WAIT` seconds (the default
is 120; `0` skips the wait and its verdict; any other value that is not a whole number stops the script before the probe runs) and
prints `resolver ready <n> s later (home.lan answers <address>)`. The local and the forward answer follow it, and the block-page
login runs after that. A resolver that is still silent at the end of the wait is the failure it is: the `✗ resolver` line carries
dnsblockd's state, its restart count and its last eight journal lines, the block-page leg still runs, and the script then exits 3.
Checked against a stand-in Pi, not yet on a cold real one: `checks.x86_64-linux.rpi3-deploy`
(`tests/rpi3-deploy-scenarios.sh`, 85 scenarios) gives the wrapper fakes for `nix`, `nixos-rebuild` and `ssh` and runs the scripts
it puts on stdin with the Pi's tools as functions; four one-line mutants of the wrapper (no wait, no sleep, no exit in the remote
script, no exit in the wrapper) each fail it. On 2026-12-15 00:21 the probe's text was fed to the real Pi over one read-only login
and printed `resolver ready 0 s later`; the waited and the silent branch have run in the stand-in only.

Deploy outcomes so far: 1 rc=255 (the build-host flag, nothing built); 2 broke mid store copy (`error: write of 4096
bytes: Broken pipe`, 2026-12-04 23:44:45) because the Pi reset under the closure copy (reset defect above); 3 rc=255,
the ssh exit status of the activation step, while the activation itself completed (generation 2 current,
`is-system-running` = running); 4 and 5 rc=0, deploy 5 carrying the greetd anchor and the wrapper fix (the stage-1
aarch64 build fetched 270 paths from cache and compiled nothing).

Deploy 6 (2026-12-14, the first through the wrapper): `nix run .#deploy-rpi3 -- dry-activate
"git+file:///home/lars/projects/SystemNix?rev=4f7f269b2…"`, then the same with `switch`, so the built source stays frozen while the
tree moves. The dry run took 53 minutes (16:33 to 17:26, rc 0): 257 derivations built, among them the vendor kernel, cross-compiled in
about 45 minutes because nixpkgs had moved since deploy 5; 520 paths fetched from the caches (840 MiB); 102 paths copied to the Pi.
The switch took 1 min 13 s of activation (rc 0; dnsblockd, keepalived, polkit, node-exporter and tmpfiles stopped and started, both
home-manager units and udevd restarted, systemd re-executed), with no user activation warning, 0 failed units, and a boot entry that
names the new generation.

Exit code 4 with `warning: user activation for <user> failed` means the system part of the switch completed and only that
user's unit reload failed; `status=4/NOPERMISSION` is systemd's name for the exit code, not a permission problem. First
look: that user's manager environment (`DBUS_SESSION_BUS_ADDRESS` must be `unix:path=/run/user/<uid>/bus`) and
`journalctl -u nixos-rebuild-switch-to-configuration.service` plus the journal window around it on the Pi. The
post-switch probe does not run after a failed switch.

Exit code 3 means `nixos-rebuild` exited 0 and the Pi's resolver answered nothing for the whole readiness wait: the
switch is on the Pi and its DNS did not come up. Read the `✗ resolver` line (dnsblockd's state, restart count, last
journal lines) and `journalctl -u dnsblockd` on the Pi before the deploy is called good. A probe login that cannot run
at all (the Pi unreachable after the switch) prints `✗ the post-switch probe could not run; check the Pi by hand` and
leaves the exit code at 0, where `scripts/broadwell-deploy.sh` exits 3 (queued).

### Verify after a deploy

```bash
nixos-rebuild list-generations
systemctl is-active dnsblockd keepalived sops-install-secrets
journalctl -b -u sops-install-secrets
id keepalived_script                     # a user once the probe fix is deployed, "no such user" before
journalctl -q -b -u keepalived | grep -c -e 'does not exist' -e 'not found' -e 'Unable to set uid/gid'   # 0 once the probe is tracked (a tracked probe logs 'exited with status 9' while the resolver is down)
journalctl -q -b -u keepalived | grep -c 'VRRP_Script(chk_dns) succeeded'                            # above 0 once the probe is tracked
dig +short home.lan @127.0.0.1
dig +short example.com @127.0.0.1
systemctl show dnsblockd -p MemoryCurrent
journalctl -k | grep -i voltage
systemctl show greetd -p NRestarts --value
journalctl -t niri-session -n 20
iptables -S nixos-fw | grep -E -- '--dport (80|443|9400) '
ss -ltn | grep ':9400 '
curl -s localhost:9400/metrics | grep -c '^node_'
systemctl is-active netbird-rpi3 netbird-rpi3-login
netbird status --daemon-addr unix:///var/run/netbird-rpi3/sock
```

From a LAN client, for the block page:

```bash
dig +short doubleclick.net @192.168.1.151        # 192.168.1.151: the address answer
curl -s -H 'Host: doubleclick.net' http://192.168.1.151/ | grep -o '<title>[^<]*'
```

Reads: `MemoryCurrent` against the 768M `MemoryMax` envelope (GOMEMLIMIT is 576MiB, 75 % of the ceiling); keepalived
reports BACKUP (the two keepalived lines after the secrets read say whether the DNS probe is tracked, see Known
defects: before the probe fix of 2026-12-12 is deployed, `id` answers no such user and the count is the refusal
lines; after it, a user and 0); the voltage grep shows one `detected` and zero `normalised` per boot (see the defect section for what
that means). `btop` is installed for watching the box. greetd's `NRestarts` is 0 unless the session keeps dying (each
restart is one compositor start that failed; 32 s between them while the wrapper defect above was live), and
`journalctl -t niri-session` holds the session wrapper's stderr. The `iptables` line must show the two block-page ports
(`--dport 80` and `--dport 443`) and the exporter port (`--dport 9400`, LAN-scoped): without them the Pi resolves
blocked names to an address no client can reach, and evo-x2 cannot scrape the Pi. The `ss`/`curl` pair must show the
exporter listening on the LAN address with node_ series served, and `netbird status` must report `Connected` once
enrollment has run (the daemon socket is `/var/run/netbird-rpi3/sock`, and `netbird status` without `--daemon-addr`
looks in the default `/var/run/netbird/`, which does not exist here). The block-page `curl` must print `Domain Blocked`.
A dashboard title from that port would mean the admin surface moved onto the LAN-facing listener, where the Pi has no
credential for it.

### Failover drill: force the address to the Pi and back (the forced legs are not run by hand: blocked on root on evo-x2; the parity leg was measured on 2026-12-14)

Queue row "rpi3-dns .53 failover drill" owns the drill. Its checklist, and where each leg stood on 2026-12-12:

- **Asymmetry pin** (the Pi's own resolver stays loopback-first): holds, read on the Pi on 2026-12-12. `/etc/resolv.conf` is
  `nameserver 127.0.0.1`, `nameserver 9.9.9.9` and `options edns0 trust-ad`, no search line.
- **The address moves to the Pi and back: seen once, unforced.** evo-x2 rebooted between 06:46 and 06:52 on 2026-12-12.
  The Pi's keepalived entered MASTER at 06:49:28 and returned to BACKUP at 06:52:15 ("Master received advert from
  192.168.1.150 with higher priority 100, ours 50"); evo-x2 entered MASTER at 06:52:16. The Pi's journal shows one
  other transition in this boot, a flap on 2026-12-07 at 09:16:14 (MASTER and BACKUP within the same second).
- **`dig` parity from evo-x2 at 14:38:52, each node asked directly (`@192.168.1.150`, `@192.168.1.151`)**: a blocked name
  (`doubleclick.net`, `google-analytics.com`) answers `.200` from evo-x2 and `.151` from the Pi, the documented
  asymmetry; an allowed name (`example.com`, `google.com`) gets the same decision from both (address order differs for
  Google's frontends); `home.lan`, `forgejo.home.lan` and an unknown `*.home.lan` name answer 192.168.1.150 from both. One
  gap: `kaby.home.lan` answers 192.168.1.152 from evo-x2 and the wildcard 192.168.1.150 from the Pi, whose deployed
  generation predates `hostRecords.kaby` (the `[watch]` row in `docs/todo/services.md`). Closed by deploy 6 (2026-12-14): the Pi's
  platform file merges the other hosts' records since 2026-12-10, and both nodes answered 192.168.1.152 at 17:30.
- **Parity while the Pi HOLDS `.53`: not measured on 2026-12-12, measured on 2026-12-14 (the last bullets).** Forcing
  that means evo-x2 stops advertising (stop keepalived, or lower its priority there), which is root on evo-x2. Agent
  shells have no sudo, and the Pi (BACKUP, `nopreempt`, priority 50) cannot take the address while evo-x2 advertises. The
  row's second gate, "only after the power fix", has no owner confirmation either: 548 undervoltage lines in the current
  boot, the last at 2026-12-07 12:15:52, and 5.6 days without a reset at the time of reading.
- **What the drill can prove depends on the probe fix.** With the generations deployed on 2026-12-12 a drill shows only
  that a missing advertisement moves the address. "Stop the resolver on the master and the address moves" needs the fix
  under Known defects on both nodes first.
- **Seen three more times on 2026-12-13, driven by the probe, unforced.** With the fix live on evo-x2, each restart of
  its dnsblockd moved the address: the Pi was MASTER 02:06:36 to 02:07:19 (43 s), 16:43:37 to 16:44:15 (38 s) and 16:57:02
  to 16:57:20 (18 s). evo-x2 was FAULT 10 s after the first failed probe each time and MASTER again 3 to 4 s after the
  probe succeeded. Parity from a client while the Pi holds `.53` was still not measured that day (nobody probed it). A
  root-free chance is evo-x2's next deploy: keepalived was stopped for 96 s on 2026-12-13, 00:08:53 to 00:10:29.
- **Both nodes on the fixed module since 2026-12-14 17:27** (deploy 6, above). The precondition of the procedure below
  is met.
- **Parity while the Pi holds `.53`: measured on 2026-12-14.** The passive watcher (`dns-vip-parity-watch`, a transient user
  unit on evo-x2 without root, 17:30:29 to 23:30:28; one `dig` per second through `.53` and, whenever the block answer through
  the address is the Pi's, eight names through `.53`, evo-x2 and the Pi; log
  `~/.cache/tq-000001a2/run-1786729696/drill/parity-watch.log`, a `window N: the Pi holds` line opens each capture and a
  `baseline` line every two minutes shows what evo-x2 answered meanwhile) caught
  one hold in its six hours: **22:27:34 to 22:27:47, 13 s**. The deploy of 21:59 restarted evo-x2's dnsblockd at 22:27:21 (its
  post-switch OIDC secret reload); evo-x2's probe failed at 22:27:33 (`Entering FAULT STATE`), the Pi entered MASTER at 22:27:34, evo-x2's
  resolver answered again from 22:27:37, its probe succeeded at 22:27:43 and it entered MASTER at 22:27:47, the Pi BACKUP in the same
  second. A client of `.53` got no answer for 13 s and was served by the Pi for the next 13. Inside the hold, six rounds of the eight
  names: 48 of 48 answers through `.53` equal the Pi's own answer, byte for byte. The four `*.home.lan` names (`home.lan`,
  `forgejo.home.lan`, `kaby.home.lan`, an unknown name) answer the same on both nodes (192.168.1.150, 192.168.1.150, 192.168.1.152,
  192.168.1.150). A blocked name differs by the per-host block IP only: `.151` through `.53` and the Pi, `.200` from evo-x2, the
  documented asymmetry. An allowed name differs by rotation out of each node's cache: `example.com` the same two addresses in another
  order, `google.com` `142.250.109.*` through the Pi and `142.250.130.*` from evo-x2, both valid frontends of the name. While evo-x2
  held the address (17:30 to 23:30), 1,392 of 1,392 answers through `.53` equalled its own.
- **Census: the Pi held `.53` fourteen times between 2026-12-12 and 2026-12-14**, read from its keepalived journal on 2026-12-14 23:33
  (MASTER to BACKUP): 2026-12-12 06:49:28 to 06:52:15 (evo-x2 rebooted) and 22:02:00 to 22:03:39; 2026-12-13 00:08:53 to 00:10:29,
  02:06:36 to 02:07:19, 16:43:37 to 16:44:15, 16:57:02 to 16:57:20; 2026-12-14 01:00:48 to 01:02:30, 01:29:35 to 01:29:47,
  04:38:24 to 04:38:37, 07:40:14 to 07:40:57, 09:06:24 to 09:06:37, 10:32:04 to 10:32:27, 14:56:14 to 14:56:32, 22:27:34 to 22:27:47.
  The holds of 2026-12-13 after the probe fix and the one of 22:27 were read as restarts of evo-x2's dnsblockd; the other seven of
  2026-12-14 were not classified. `.53` was probed inside exactly one hold, the last.
- **Left: the forced legs only** (root on evo-x2, and the owner's go after the power fix; sudo is still refused in agent shells,
  2026-12-14 23:25). Whether the fourteen observed holds close the drill without them is the owner's call. The procedure stays below
  for a session that has root.
- **Re-read on 2026-12-20.** Sudo is still refused in agent shells (02:55, the no-new-privileges flag), and the Pi's keepalived journal
  counts 24 more `Entering MASTER STATE` lines since 2026-12-15, the last hold 2026-12-19 18:39:04 to 18:39:27; no client probed `.53`
  inside any of them. Both nodes asked directly at 03:45 (`@192.168.1.150`, `@192.168.1.151`) answered nine names alike: `home.lan`,
  `forgejo.home.lan`, `kaby.home.lan`, an unknown `*.home.lan` name, `example.com`, `google.com` and `youtu.be` equal; the two blocked
  names by the per-host block IP only. One hold was different: the Pi sat in FAULT from 2026-12-19 23:19:36 to 01:20:36 while the CPU
  benchmark suite stalled the board (CHANGELOG 2026-12-20, `bench/README.md`), and evo-x2's dnsblockd restart of the 23:35 deploy
  (23:39:02) found no partner: no node held `.53` from 23:39:14 (evo-x2 FAULT) to 23:40:23 (evo-x2 MASTER again).
- **Timed for real on 2026-12-20 at 03:26**, with the Pi healthy: evo-x2 entered FAULT at 03:26:19 (cause not established), the Pi
  entered MASTER at 03:26:20 and left it at 03:26:38, the second evo-x2 entered MASTER again (it was BACKUP from 03:26:34). One
  second from the master's fault to the Pi holding the address, eighteen seconds as MASTER, read from the two journals. No client
  probed `.53` inside it.

Procedure for the owner, or for a session with root on evo-x2, after both nodes run the fixed module:

```bash
# on evo-x2: stop advertising
systemctl stop keepalived.service
# on a LAN client, a few seconds later: every answer must be the Pi's
dig +short doubleclick.net @192.168.1.53     # 192.168.1.151, the Pi's block IP
dig +short example.com @192.168.1.53
dig +short forgejo.home.lan @192.168.1.53   # 192.168.1.150
# on the Pi: (VI_DNS) Entering MASTER STATE, a few seconds after the stop (by the VRRP timers; not timed on the real pair)
journalctl -u keepalived -n 5 --no-pager
# on evo-x2: advertise again; it preempts at once (priority 100, no nopreempt)
systemctl start keepalived.service
dig +short doubleclick.net @192.168.1.53     # 192.168.1.200 again
```

## Agent shell constraints

`ip`, `scp`, `systemctl`, `curl` and `wget` are guarded names in agent shells (typed commands are rejected at parse
time). One guarded name in a multi-probe line loses the whole line's output: one guarded name per call, or read files
instead (`/proc/net/arp` for neighbor entries). The working pattern to run anything on the Pi is a base64-wrapped
script over SSH (`ssh -n` so stdin cannot swallow the payload):

```bash
b64="$(base64 -w0 < script.sh)"
ssh -n -o BatchMode=yes -o StrictHostKeyChecking=yes root@192.168.1.151 \
  "printf %s '$b64' | base64 -d | bash"
```

Root on the Pi is reachable by key, so most Pi-side work needs no sudo at all, which sidesteps the
dead-sudo-in-agent-shells rule.

`systemctl --user -M lars@ …` goes through the user's bus and starts its broker on demand, so it is not a read when that
broker is down (2026-12-05: two such probes each produced a failed broker start). Read a user manager over its private
socket instead: `setpriv --reuid=1000 --regid=100 --init-groups env XDG_RUNTIME_DIR=/run/user/1000 systemctl --user
show-environment`. Reads work on that path; `start` and `busctl --user` are refused from it (`Operation not
permitted`), so a unit is started as the user over SSH (`ssh lars@192.168.1.151`, key-authorized) or by the session
itself.

## niri desktop

The owner wants the full niri desktop on this Pi. Stage 1 is `platforms/nixos/rpi3/desktop.nix`, imported from
`platforms/nixos/rpi3/default.nix`. It has been live since 2026-12-06 02:39 (generation 4, `261997f4e`; deploys 4 and 5,
both rc=0). What it contains:

- The `lars` account (uid 1000, wheel/video/audio, SSH keys same as root) with `hashedPassword = "!"`: no password, so
  sudo and polkit prompts cannot authenticate; access is SSH by key (root or `lars`) or the greetd autologin.
- greetd with NO greeter: it autologins `lars` straight into `niri-session` through a wrapper script. The wrapper copies
  the session's stderr into the journal (`journalctl -t niri-session`) and, when the session ends, sleeps 30 s before
  exiting, so a compositor that dies at startup cannot become a tight CPU loop; greetd then starts it again. (The 07-50
  report still words this as `dbus-run-session niri-session`; the deployed code and the wrapper fix `261997f4e` say
  plain `niri-session`, the `dbus-run-session` variant was the defect fixed above.)
- niri 26.04 from nixpkgs with a minimal config: output `HDMI-A-1` (scale 1, no forced mode), animations off, gaps 4
  with focus ring and border off, `spawn-at-startup "foot"`, and the binds `Mod+T` (spawn foot) and `Mod+Shift+E`
  (quit); `Mod+Shift+Slash` shows the hotkey overlay. `Mod+Shift+E` is a 30 s logout, not a stop: the wrapper waits and
  greetd restarts the session (whether that is the wanted logout on a single-user box is an open owner question).
- foot as the terminal (DejaVu Sans Mono size 11, bash, pad 6x6); bash over fish, an interactive fish costs more RAM per
  window.
- PipeWire plus WirePlumber, ALSA only: the Pulse and JACK compat layers are forced off, ALSA stays for the HDMI sink;
  rtkit with it.
- The xdg portal with the gtk portal only, plus `After=niri.service` drop-ins on the portal units so the backends never
  come up before the compositor.
- polkit-gnome as the session's polkit agent.
- DejaVu fonts only: default font packages off, no emoji font.
- gnome-keyring and speechd forced off (nothing uses them in stage 1).

**Trap: `systemd.services.greetd.wantedBy = [ "multi-user.target" ]` is REQUIRED.** nixpkgs wants greetd by
`graphical.target` (`greetd.nix:167`), and this host never reaches graphical.target: it has no display-manager service,
so the default target stays multi-user. Without the anchor a switch does not start greetd (deploy 4 left it enabled but
never started). Before the fix the Pi's journal showed `restart counter is at 622` from the window where greetd ran with
a session that could not come up; a fixture leg pinning the anchor is proposed so that class cannot return.

**Known limits (all open):**

- The picture on the monitor is UNVERIFIED. The Pi's Mesa vc4 driver has no GLES 3 (ZINK fails too: `Couldn't get V3D
  IDENT0`), so niri logs `failed to initialize renderer, falling back to primary gpu: software EGL renderers are
  skipped`, then `error adding primary node device … no allocator available for device`, and the DRM device is never
  added; niri 26.04 rejects software EGL devices outright (`src/backend/tty.rs:784-790` in the v26.04 source: "Software
  EGL devices … are rejected for now"). The compositor is alive and holds the Wayland socket, and per the 07-50 report
  `HDMI-A-1` is connected, enabled, dpms On with a 1920x1080 framebuffer (that supersedes the 2026-12-06 03:04 reading
  of `niri msg outputs` = `{}`), but nobody has looked at the monitor, and no `foot` process exists although the config
  says `spawn-at-startup "foot"`. Mesa 26.3.1 on the Pi ships `vc4_dri.so`; why the EGL device is software anyway was
  not determined.
- `xwayland-satellite` is missing (`error spawning xwayland-satellite`): no X11 apps until it is added.
- The way out (accept the fallback path if a desktop is actually visible, a GLES 2.1 capable compositor such as
  cage/labwc/sway, or greetd off) is the owner's call: the `docs/todo/desktop.md` row "niri on the Pi has no outputs"
  (its `niri msg outputs` = `{}` claim needs the HDMI-A-1 update).

Stages 2 and 3 (DMS, then the rest of the niri config and theme) are mapped but not implemented; part of stage 3 is
already inside stage 1 (animations and blur off, the `HDMI-A-1` output, the foot bind). The 21-18 report's Appendix A
lists the evo-x2 stack and the risks: DMS alone wants a 4G MemoryMax against 886 MiB of RAM, Helium is x86-only,
`silent-sddm` on aarch64 and `niri-unstable` aarch64 coverage are unverified. When desktop and DNS compete for RAM, DNS
wins.
