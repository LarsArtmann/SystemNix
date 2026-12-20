# The Television (LG 65UP75003LF, rooted)

**Hardware:** LG 65UP75003LF (65", webOS 6.5.3, firmware 03.53.45), the second display of the desk on evo-x2's `DP-2` (the first is the 31.5" monitor of [display-telemetry.md](display-telemetry.md))
**Address:** `television.home.lan` = `hostRecords.television` (`platforms/common/dns-local.nix`), 192.168.1.10, on the Wi-Fi (owner ruling 2026-12-18); MAC `dc:03:98:77:85:f8`
**Root access:** the Homebrew Channel (rooted 2026-12-18); SSH on port 22 with the key of evo-x2 only
**In the tree:** `pkgs/television/` (the boot hook, the dnsblockd certificate, the host key fingerprint, the apply script; `nix run .#television`) and `modules/nixos/services/home-assistant-television.nix` (the pairing step)

`tv.home.lan` is **not** the television: it is the dashboard this host serves for it ([television-dashboard.md](television-dashboard.md)).

## What SystemNix does with it

| Piece                        | Where on the television or this host                                                  | What it is                                                                                                                                      |
| ---------------------------- | ------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| The boot hook `50-systemnix` | `/var/lib/webosbrew/init.d/50-systemnix`                                              | DNS to dnsblockd only, the telnet shell limited to evo-x2, SSH with the key only, the certificate authority of dnsblockd, a boot stamp          |
| `dnsblockd-ca.pem`           | `/var/lib/webosbrew/systemnix/dnsblockd-ca.pem`                                       | The certificate authority of dnsblockd on evo-x2 (the block page answers HTTPS with certificates minted from it)                                |
| `authorized_keys`            | `/home/root/.ssh/authorized_keys`                                                     | Exactly the keys `television-apply` names (default: the public half of `~/.ssh/id_ed25519`); the hook starts `dropbear` with the key file there |
| The update block             | the marker `/var/luna/preferences/webosbrew_block_updates`                            | LG's firmware updates stay off: an update can remove root                                                                                       |
| The pairing record           | the television's pairing store, kind `com.webos.secondscreen.gateway.clientprofile:1` | One record for Home Assistant, `vendorId systemnix`, made by the pairing step over SSH (LG's own records stay untouched)                        |
| The pairing step             | `home-assistant-television-pair.service` (+ timer, every 10 min)                      | Pairs the television with Home Assistant without a prompt on the screen and seeds its config entry                                              |

The television runs no Nix: the files it needs live in this tree and are put there by one script.

## Root access and how it is kept narrow

The Homebrew Channel starts, at every boot, a root shell on telnet (port 23) and an SSH daemon that also takes passwords. The hook that SystemNix carries (`pkgs/television/50-systemnix`) runs after it and narrows both:

- **Telnet (port 23)** answers evo-x2 only (`iptables`, source 192.168.1.150). It is the fallback door for the day SSH fails; `touch /var/luna/preferences/webosbrew_telnet_disabled` on the television ends it from the next boot on. Whether to close it for good is an open decision (todo `docs/todo/desktop.md`).
- **SSH (port 22)** takes the key only: the hook replaces a daemon that is not running, or one that takes passwords, by `dropbear -R -s -p 22`, detached.
- **The television proves its identity** before anything is sent to it: `television-apply` and the pairing step compare the host key it presents with `pkgs/television/host-key.sha256` and refuse on a difference (a device that takes the television's address cannot be handed the key).
- **DNS** leaves the television for dnsblockd only (every other destination on port 53 and DNS over TLS is refused); the system certificate store is overlaid by a copy that carries dnsblockd's authority, so the block page answers HTTPS.

Developer mode: the Homebrew Channel needs LG's developer mode, which runs out (about 50 hours after it is switched on). Whether root survives that limit is an open watch (todo `docs/todo/desktop.md`, "does root survive the developer-mode limit").

## Apply the files

```sh
nix run .#television             # put the files there, run the hook, read each of them back
nix run .#television -- --check  # compare only: write nothing, exit 1 on any difference
```

`television-apply` proves the host key, writes the hook, the certificate and the key file, asks the Homebrew Channel to keep the updates blocked, runs the hook over SSH and compares what it reads with the tree. It needs no root on this host (it uses the owner's SSH key). Details and the undo: [pkgs/television/README.md](../../pkgs/television/README.md).

The hook runs at every boot on its own; `systemnix-boot-stamp` under `/var/lib/webosbrew/` names the last boot it ran in:

```sh
ssh root@television.home.lan 'cat /var/lib/webosbrew/systemnix-boot-stamp; iptables -S SYSTEMNIX_OUT | head -3; pidof dropbear'
```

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

The television wakes with its remote or with LG's "Turn on via Wi-Fi" (magic packet; off by default). Wake-on-LAN from evo-x2 gave no answer on 2026-12-19 17:28 while the set was off: the free path needs the setting on the television first (todo `docs/todo/desktop.md`). evo-x2 sees the set on `DP-2`; `sensor.tv_state` and `sensor.tv_hours_showing_today` in Home Assistant come from the kernel's view of that link ([display-telemetry.md](display-telemetry.md)).

## Traps

- **The pairing step needs capabilities the tree's `harden` takes away.** Root reads the owner's SSH key under `/home` and hands its files to Home Assistant's user inside that user's directory: `chown` needs `CAP_CHOWN`, the write there `CAP_DAC_OVERRIDE`, the mode bits of a file root does not own `CAP_FOWNER`. The search capability alone failed every run of the timer's unit at the `chown` with EPERM (16 runs on 2026-12-19, generation 1071), and no build sandbox sees a dropped capability: only the live unit does. The unit carries the four capabilities since commit `5abe33673`.
- **The media player's id follows the entry's unique ID.** An entry without the device id gives `media_player.unnamed_device` (and a `webostv` warning "without a unique ID" at every start); with it, `media_player.television`. The step reads the id over the websocket hello of port 3000: a set that is off when the entry is seeded gets its id at the next look (and one restart of Home Assistant).
- **The device registry keeps what the first start made.** The device of the entry carries both identifiers (`webostv` with the device id, and `webostv` with none), and the entity row `switch.television_screen` (`unique_id` `None_screen`, disabled by the integration) stays from the time before the id; both are harmless.
- **A key that was printed is burned.** The client key is a secret like any other: never `cat` the key file or the config entry into a session's output; read the entity id (above) or the receipt instead.
- **`tv.home.lan` is this host.** The television is `television.home.lan` (192.168.1.10); ports 3000, 3001 and 8080 on `tv.home.lan` are evo-x2's services ([display-telemetry.md](display-telemetry.md), "What was learned").
- **`--forget` against a television that does not answer forgets nothing**: the key stays and the step says so; run it again when the set is on.
- **The Homebrew Channel's daemon takes passwords until the hook runs.** Between its start and the hook (seconds at boot) port 22 takes a password; the hook replaces it.

## Related

- [television-dashboard.md](television-dashboard.md): the screen this host serves for the television.
- [display-telemetry.md](display-telemetry.md): what evo-x2 reads about the set on `DP-2`, and the research note on its firmware and hotel mode.
- [pkgs/television/README.md](../../pkgs/television/README.md): the files that live on the television and the script that puts them there.
- [home-assistant.md](home-assistant.md): the instance the pairing step writes into.
