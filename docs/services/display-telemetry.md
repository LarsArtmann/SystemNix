# Display Telemetry (what the monitor and the TV are doing, published for Home Assistant)

**Module:** `modules/nixos/services/display-telemetry.nix` (`services.display-telemetry`, enabled in `platforms/nixos/system/configuration.nix`)
**Sampler:** `modules/nixos/services/_display-telemetry-scripts.nix` (one `writeShellApplication`, so shellcheck runs at build)
**Output:** `/run/display-telemetry/telemetry.json` (tmpfs, replaced by rename, readable by every user)
**Consumer:** `services.home-assistant.displays` ([home-assistant.md](./home-assistant.md))
**No network surface:** no port, no vHost, no tile.

## What it is and why

The desk has two displays on evo-x2's DisplayPort outputs: a 31.5" LG 4K monitor on `DP-1` and the LG 65UP75003LF TV on `DP-2`. Neither tells the host anything by itself. The kernel exposes a little (is the connector connected, does the desktop drive it), the monitor answers more over DDC/CI (its power mode, brightness, input, its usage counter, its firmware level), and the metered plug tells how much the load behind it draws.

This sampler brings the first two together, every 15 seconds, into one JSON file that Home Assistant reads. Home Assistant does not read the displays itself: it runs under a closed device policy, and a DDC/CI read needs write access to the display's i2c bus, which a network-facing service has no business holding.

The one thing only DDC/CI can tell, and the reason the monitor's own report is in the file: **the monitor in standby still answers DDC/CI and still looks driven to the kernel.** Measured 2026-12-14 from 14:37: the plug read 0.0 W, the monitor reported power mode `0x05`, and its connector read `connected`, `enabled`, `dpms On` the whole time. From the kernel's view alone a standby monitor and a monitor showing a picture are the same state.

## The file

Schema 1. A sample taken while the monitor was in standby (2026-12-14 23:19):

```json
{
  "schema": 1,
  "measured_at": 1797286797,
  "displays": {
    "DP-1": {
      "model": "LG HDR 4K",
      "serial": "510NTNHPZ455",
      "connected": true,
      "enabled": true,
      "dpms": "On",
      "ddc": {
        "brightness": 30,
        "color_preset_code": "x0b",
        "color_preset": "user1",
        "input_code": "x00",
        "input": "DisplayPort-1",
        "volume": 43,
        "muted": false,
        "usage_hours": 2666,
        "firmware": "3.2",
        "power_mode_code": "x05",
        "power_mode": "off"
      }
    },
    "DP-2": {
      "model": "LG TV SSCR2",
      "serial": null,
      "connected": true,
      "enabled": true,
      "dpms": "On",
      "ddc": null
    }
  }
}
```

| Field | Source | Meaning |
| --- | --- | --- |
| `measured_at` | sampler | epoch second the sample started; Home Assistant treats a sample older than 90 s as gone (`services.home-assistant.displays.staleSeconds`) |
| `model`, `serial` | EDID string descriptors (`fc`, `ff`) | `null` when the display is disconnected or sends no descriptor (the TV sends no serial) |
| `connected` | `/sys/class/drm/<connector>/status` | the display's hot-plug is asserted |
| `enabled`, `dpms` | same directory | the desktop drives the connector; `dpms` is `On`, `Off`, `Standby` or `Suspend` |
| `ddc` | DDC/CI | `null` when nothing was read or the display did not answer |
| `ddc.power_mode` | VCP `0xD6` | `on` (`0x01`), `standby` (`0x02` to `0x04`), `off` (`0x05`); the raw value is `power_mode_code` |
| `ddc.input` | VCP `0x60` | `DisplayPort-1`, `HDMI-1`, `HDMI-2`, or the raw code when the monitor names none of those |
| `ddc.brightness`, `ddc.volume` | VCP `0x10`, `0x62` | percent |
| `ddc.color_preset`, `ddc.muted` | VCP `0x14`, `0x8D` | `user1`, `6500k`, `9300k`; `true` or `false` |
| `ddc.usage_hours` | VCP `0xC0` | the monitor's own usage counter, hours. It is not "hours showing": it rose by two in ten hours on 2026-12-14 of which the monitor showed a picture for under two |
| `ddc.firmware` | VCP `0xC9` | the firmware level, as major and minor |

## Sampling

- Every `intervalSeconds` (15). One DDC/CI read of the eight features takes about one second; 30 reads back to back gave 30 answers (2026-12-14, monitor showing a picture).
- DDC/CI is read only for a display listed with `ddc = true` (evo-x2: `DP-1`), and only while that connector is `connected`, `enabled` and `dpms On`. A display the desktop has switched off is left alone. The TV (`DP-2`) has no working DDC/CI on this link ("DDC communication failed", known since 2026-11-07) and is sampled from the kernel's view only.
- A display that does not answer is a sample with `ddc: null`, not a failure. The journal gets one line per change ("DDC/CI answers", "DDC/CI does not answer"), not one per sample.
- The sampler only reads. It never writes a VCP feature: LG-specific writes have bricked monitors (ddcutil issue 419, an LG 38WN95CP-W).
- The i2c bus is resolved per connector from `/sys/class/drm/card*-<connector>/i2c-*` (here `i2c-10` for `card1-DP-1`, the amdgpu aux bus), never hardcoded.

## DDC/CI facts about this monitor (2026-12-14, evo-x2)

- MCCS 2.1, VCP 2.1, Realtek controller (VCP `0xC8`). Firmware level `3.2` (VCP `0xC9` = `xff xff x03 x02`: major and minor are the third and fourth byte).
- **Input source reads `0x00` while the monitor shows its DisplayPort input.** The capability string lists `0x0f` for DisplayPort-1; the live value is `0x00` (ddcutil prints "Invalid value"). The sampler reads both as `DisplayPort-1`.
- `ddcutil` refuses to start without a directory for its adaptive-sleep statistics ("Unable to determine dynamic sleep stats file name"), and a dynamic user has no home: the unit sets `XDG_CACHE_HOME` to its `CacheDirectory`. Without it every read fails before the first byte, and the sampler reports a silent display.
- EDID: manufacturer `GSM`, product `0x7824`, name "LG HDR 4K", serial `510NTNHPZ455`, made week 10 of 2025, 70 x 40 cm panel. That EDID name is shared across LG's 32" budget 4K line; it does not name the model.

## Unit shape

- `wantedBy = multi-user.target`; `startLimitBurst = 5`, `startLimitIntervalSec = 300`; `onFailure` = `notify-failure@%n.service`.
- `DynamicUser` with `SupplementaryGroups = [ "i2c" ]`: the sampler is never root. The group and the `/dev/i2c-*` permissions come from `hardware.i2c.enable`, which the module asserts when any display has `ddc = true`.
- `harden { MemoryMax = "64M"; }` (ProtectSystem full, ProtectHome, NoNewPrivileges, empty capability set), `serviceDefaults { }` (Restart always, RestartSec 5s), `ioTier.background`.
- `RuntimeDirectory = display-telemetry` (`/run/display-telemetry`, mode 0755), `CacheDirectory = display-telemetry`, `UMask = 0022`: the file is 0644, which is how the `hass` user reads it.
- `WatchdogSec = 2min`; the sampler sends `WATCHDOG=1` after every sample. A sample is seconds, so two minutes of silence is a wedged sampler: systemd stops it, the restart policy brings it back, and the failure lands in the same `onFailure` toast as a crash.
- Proven in the unit's sandbox shape on the real monitor (2026-12-14, a transient unit with every key of `harden`, as root because the live system had no `i2c` group yet): one sample in 1.1 s with all eight readings, and the standby sample above.

## Monitoring

- Unit state through `services.integration.display-telemetry` (`monitored = true`): system-health reports state, restarts and crash loops.
- Staleness is the consumer's check: Home Assistant turns every display sensor `unavailable` once the sample is older than 90 s, so a dead sampler shows on the dashboard instead of passing old readings off as current ones.

## Verify

```bash
systemctl status display-telemetry.service                                  # active (running)
cat /run/display-telemetry/telemetry.json | jq .                            # a fresh sample
jq '.measured_at' /run/display-telemetry/telemetry.json                     # within 15 s of `date +%s`
journalctl -u display-telemetry -n 20                                       # one line per DDC/CI change, no sample spam
getent group i2c                                                            # the group exists after hardware.i2c.enable
ls -l /dev/i2c-10                                                           # crw-rw---- root i2c
id -nG lars | tr ' ' '\n' | grep -x i2c                                      # lars is in it (in a session started after the deploy)
ddcutil --bus 10 getvcp 10 D6 --brief                                       # as lars, without sudo
```

## Traps

- **`i2c` in `extraGroups` created nothing.** `platforms/nixos/system/configuration.nix` listed `"i2c"` for lars since 2026-10, but no module created the group, so membership was silently ignored, `/dev/i2c-*` stayed `root root 0600`, every unprivileged `ddcutil` call failed `EACCES`, and the niri brightness keys (`ddcutil setvcp 10 + 10 || brightnessctl set +5%`, `platforms/nixos/desktop/niri-wrapped.nix`) always took the `brightnessctl` branch. Fixed 2026-12-14 with `hardware.i2c.enable = true` (creates the group and the `70-i2c.rules` udev rule, `GROUP="i2c", MODE="660"`). The membership applies to sessions started after the deploy; a shell that was open before keeps its old groups.
- `/sys/class/drm/*/edid` reports a size of 0 whether or not it holds an EDID: `test -s` is false for a display that is connected. The sampler reads the bytes instead.
- A `local` with the same name as a global array replaces it for the whole function: the sampler's first run iterated over the string `{}` instead of the display list. The accumulating JSON is `collected`; the list stays `displays`.
- Nix: `lib.concatMapStringsSep` takes a list, and an attrset of displays is a map. `lib.mapAttrsToList` first.
