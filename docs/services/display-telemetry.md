# Display Telemetry (what the monitor and the TV are doing, published for Home Assistant)

**Module:** `modules/nixos/services/display-telemetry.nix` (`services.display-telemetry`, enabled in `platforms/nixos/system/configuration.nix`)
**Sampler:** `modules/nixos/services/_display-telemetry-scripts.nix` (one `writeShellApplication`, so shellcheck runs at build)
**Output:** `/run/display-telemetry/telemetry.json` (tmpfs, replaced by rename, readable by every user)
**Consumer:** `services.home-assistant.displays` ([home-assistant.md](./home-assistant.md))
**Checked after a deploy:** §29 of `scripts/post-deploy-check.sh` (the unit, the age of the sample, why a DDC/CI read gave nothing, and Home Assistant's journal for template errors). `./scripts/post-deploy-check.sh --section-29-only` runs it alone.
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

| Field                           | Source                               | Meaning                                                                                                                                                                                                                                                                                                                                          |
| ------------------------------- | ------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `measured_at`                   | sampler                              | epoch second the sample started; Home Assistant treats a sample older than 90 s as gone (`services.home-assistant.displays.staleSeconds`)                                                                                                                                                                                                        |
| `model`, `serial`               | EDID string descriptors (`fc`, `ff`) | `null` when the display is disconnected or sends no descriptor (the TV sends no serial)                                                                                                                                                                                                                                                          |
| `connected`                     | `/sys/class/drm/<connector>/status`  | the display's hot-plug is asserted                                                                                                                                                                                                                                                                                                               |
| `enabled`, `dpms`               | same directory                       | the desktop drives the connector; `dpms` is `On`, `Off`, `Standby` or `Suspend`                                                                                                                                                                                                                                                                  |
| `ddc`                           | DDC/CI                               | `null` when nothing was read or the display did not answer                                                                                                                                                                                                                                                                                       |
| `ddc.power_mode`                | VCP `0xD6`                           | `on` (`0x01`), `standby` (`0x02` to `0x04`), `off` (`0x05`); the raw value is `power_mode_code`                                                                                                                                                                                                                                                  |
| `ddc.input`                     | VCP `0x60`                           | `DisplayPort-1`, `HDMI-1`, `HDMI-2`, or the raw code when the monitor names none of those                                                                                                                                                                                                                                                        |
| `ddc.brightness`, `ddc.volume`  | VCP `0x10`, `0x62`                   | percent                                                                                                                                                                                                                                                                                                                                          |
| `ddc.color_preset`, `ddc.muted` | VCP `0x14`, `0x8D`                   | `user1`, `6500k`, `9300k`; `true` or `false`                                                                                                                                                                                                                                                                                                     |
| `ddc.usage_hours`               | VCP `0xC0`                           | the monitor's own usage counter, hours. It is not "hours showing": it rose by two in ten hours on 2026-12-14 of which the monitor showed a picture for under two                                                                                                                                                                                 |
| `ddc.firmware`                  | VCP `0xC9`                           | the firmware level, as major and minor                                                                                                                                                                                                                                                                                                           |
| `ddc.picture_mode`              | VCP `0x15`                           | LG's picture mode (`custom`, `cinema`, `reader`, the game modes), or the raw value when it names none of those (`picture_mode_code` is always the raw value). This monitor answers `x0b`, `custom`.                                                                                                                                              |
| `ddc.response_time`             | VCP `0xF7`                           | `off`, `faster`, `fast`, `normal` (`response_time_code` raw). This monitor: `fast`.                                                                                                                                                                                                                                                              |
| `ddc.adaptive_sync`             | VCP `0xF8`                           | `off`, `basic`, `extended`. This monitor answers `xff`, no valid value, so the field holds the code.                                                                                                                                                                                                                                             |
| `ddc.black_stabilizer`          | VCP `0xF9`                           | 0 to 100.                                                                                                                                                                                                                                                                                                                                        |
| `ddc.gamma_mode`                | VCP `0xFE`                           | `mode-1` to `mode-4` (`gamma_mode_code` raw). This monitor answers `x03`, `mode-2`.                                                                                                                                                                                                                                                              |
| `ddc.energy_saving_code`        | VCP `0xF6`                           | `x00` off, `x01` low, `x02` high. Only the code is published.                                                                                                                                                                                                                                                                                    |
| `ddc_error`                     | sampler                              | why `ddc` is `null`: `permission` (the i2c device node is not open to the i2c group, a fault of this host), `no-bus` (the kernel gives the connector no i2c bus), `timeout`, `partial` (the display answered, but not every feature), `silent` (the bus is open and the display does not answer). `null` when the read succeeded or was not due. |
| `ddc_error_detail`              | ddcutil                              | the first line ddcutil printed, or `null`.                                                                                                                                                                                                                                                                                                       |

## Sampling

- Every `intervalSeconds` (15). One DDC/CI read of the fourteen features (eight of the standard set and six of LG's own) takes about two seconds; 30 reads back to back of the first eight gave 30 answers (2026-12-14, monitor showing a picture).
- DDC/CI is read only for a display listed with `ddc = true` (evo-x2: `DP-1`), and only while that connector is `connected`, `enabled` and `dpms On`. A display the desktop has switched off is left alone. The TV (`DP-2`) has no working DDC/CI on this link ("DDC communication failed", known since 2026-11-07) and is sampled from the kernel's view only.
- A read that gives nothing is a sample with `ddc: null` and `ddc_error` naming why. `permission` and `no-bus` are faults of this host and make the monitor's state `unreadable` in Home Assistant; `timeout`, `partial` and `silent` are states of the display. The journal gets one line per change, not one per sample. Until generation 1055 the sample said `ddc: null` for all of them, so a sampler that could not open the bus looked like a monitor that kept silent.
- The sampler only reads. It never writes a VCP feature: LG-specific writes have bricked monitors (ddcutil issue 419, an LG 38WN95CP-W).
- The i2c bus is resolved per connector from `/sys/class/drm/card*-<connector>/i2c-*` (here `i2c-10` for `card1-DP-1`, the amdgpu aux bus), never hardcoded.

## The Home Assistant sensors

`services.home-assistant.displays` turns the file into eight template sensors. They read it through one `command_line` sensor, `sensor.display_telemetry` (the sample time as its state, the sample under its `displays` attribute), and they render again whenever that entity changes. Once the sample is older than `staleSeconds` (90) all of them are `unavailable`: a dead sampler cannot pass old readings off as current ones. A missing file reads as an empty sample, which makes them `unavailable` without an error line.

| Entity                        | State                                                                                                                                                                                                                                                                                                                                                                                                              |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `sensor.monitor_state`        | what the monitor does with this host's picture (table below)                                                                                                                                                                                                                                                                                                                                                       |
| `sensor.monitor_power_mode`   | `on`, `standby`, `off` (VCP `0xD6`)                                                                                                                                                                                                                                                                                                                                                                                |
| `sensor.monitor_input_source` | `DisplayPort-1`, `HDMI-1`, `HDMI-2`, or the raw code (VCP `0x60`)                                                                                                                                                                                                                                                                                                                                                  |
| `sensor.monitor_brightness`   | percent (VCP `0x10`)                                                                                                                                                                                                                                                                                                                                                                                               |
| `sensor.monitor_picture_mode` | LG's picture mode (VCP `0x15`), `custom` on this monitor                                                                                                                                                                                                                                                                                                                                                           |
| `sensor.monitor_firmware`     | the firmware level (VCP `0xC9`), `3.2`                                                                                                                                                                                                                                                                                                                                                                             |
| `sensor.monitor_usage_hours`  | the monitor's usage counter in hours (VCP `0xC0`). It is not "hours showing": it rose by two in ten hours of 2026-12-14 of which the monitor showed a picture for under two                                                                                                                                                                                                                                        |
| `sensor.tv_state`             | the same classification for the television: from the kernel's view of its connector (its DDC/CI does not answer on this link) and, since 2026-12-20, from the set's media player (`media_player.television`, `services.home-assistant.displays.tvEntity`). With "Turn On Via WiFi" on in the set's network settings its connector stays connected in standby, so the player decides between `showing` and `asleep` |

`monitor_state` and `tv_state` are decided top down, and the first line that matches wins:

| State         | When                                                                                                                                                                                                                   |
| ------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `absent`      | the connector is not connected                                                                                                                                                                                         |
| `blank`       | connected, and the desktop does not drive it (`enabled` false, or `dpms` not `On`)                                                                                                                                     |
| `showing`     | the desktop drives it and the display shows this host: with DDC/CI, power mode `on` on a DisplayPort input; without, the kernel's view alone, and for the television also a media player that is missing or reads `on` |
| `other-input` | the display is on and shows another device's input                                                                                                                                                                     |
| `asleep`      | the desktop drives it and the display ignores it (standby, or off at its own button); for the television since 2026-12-20, while its media player reads `off` or `unavailable`                                         |
| `unreadable`  | the desktop drives it and the sampler cannot ask: `ddc_error` is `permission` or `no-bus`, a fault of this host                                                                                                        |
| `silent`      | the desktop drives it, the bus is open, and the display does not answer                                                                                                                                                |

**A template is proven only by rendering it.** The build-time gate of the Home Assistant module validates the YAML and loads every component; it never renders a template. Generations 1056 to 1058 shipped `monitor_state` with `is startswith("DisplayPort")`, a filter written as a Jinja test: the gate was green, `hass --script check_config` was green, and every render failed ("No test named 'startswith'"), so the sensor read `unknown` from its first deploy on 2026-12-14 22:31 to the evening of 2026-12-15. Two guards exist since:

- an eval assertion in `home-assistant.nix` refuses a filter written as a Jinja test in any template sensor (leg `filter-as-jinja-test` in `scripts/negative-test-lints.sh`);
- post-deploy §29 fails on a template error in the instance's journal.

To prove a change to these templates before a deploy, run the rendered config in a scratch instance. The rendered config comes from `nix eval --json .#nixosConfigurations.evo-x2.config.services.home-assistant.config`; the instance is the deployed `hass` with a scratch config directory, the unit's `PYTHONPATH` and `XDG_DATA_HOME` on the loopback port. Write samples into the file the `command_line` sensor reads and read the entity states through the REST API with a scratch token. Nine samples cover the table: the seven monitor states, the television showing, and a stale sample. On 2026-12-15 the fixed templates rendered all nine as expected and the old template failed the two in which the monitor shows a picture.

## DDC/CI facts about this monitor (2026-12-14, evo-x2)

- MCCS 2.1, VCP 2.1, Realtek controller (VCP `0xC8`). Firmware level `3.2` (VCP `0xC9` = `xff xff x03 x02`: major and minor are the third and fourth byte).
- **Input source reads `0x00` while the monitor shows its DisplayPort input.** The capability string lists `0x0f` for DisplayPort-1; the live value is `0x00` (ddcutil prints "Invalid value"). The sampler reads both as `DisplayPort-1`.
- `ddcutil` refuses to start without a directory for its adaptive-sleep statistics ("Unable to determine dynamic sleep stats file name"), and a dynamic user has no home: the unit sets `XDG_CACHE_HOME` to its `CacheDirectory`. Without it every read fails before the first byte, and the sampler reports a silent display.
- EDID: manufacturer `GSM`, product `0x7824`, name "LG HDR 4K", serial `510NTNHPZ455`, made week 10 of 2025, 70 x 40 cm panel. That EDID name is shared across LG's 32" budget 4K line; it does not name the model.
- The capability string lists `14(05 08 0b) 60(11 12 0f 00) D6(01 04)` and `F4`, and none of LG's other codes. Six of them answer anyway (table below), which the 49U950A-W documents too: "some VCP codes are not listed as supported by the monitor although they can be read and set".

## The LG codes (2026-12-15, read only)

LG keeps its own VCP codes above `0xE4`. The names below are from Christian Weiske's table of the 49U950A-W ([cweiske.de](https://cweiske.de/protocols/lg-49U950A-W.htm), read 2026-12-15): the codes are LG's, the names are that 2019 monitor's, and they were not compared with this monitor's OSD. The read column is what this monitor answered on 2026-12-15 while it showed a picture.

| Code   | Weiske's table                                                                                                                                     | This monitor reads     | The sampler publishes     |
| ------ | -------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------- | ------------------------- |
| `0x15` | picture mode: `01` reader, `06` colour weakness, `0b` custom, `0f` sRGB, `19` DCI-P3, `1e` FPS, `1f` RTS, `27` HDR effect, `30` cinema, `31` vivid | `x0b`                  | `picture_mode: custom`    |
| `0xF6` | SMART ENERGY SAVING: `0` off, `1` low, `2` high                                                                                                    | `x00`                  | `energy_saving_code: x00` |
| `0xF7` | response time: `0` off, `1` faster, `2` fast, `3` normal                                                                                           | `x02`                  | `response_time: fast`     |
| `0xF8` | Adaptive-Sync: `0` off, `2` basic, `3` extended                                                                                                    | `xff` (no valid value) | `adaptive_sync: xff`      |
| `0xF9` | black stabilizer, reads 0 to 100                                                                                                                   | `50`                   | `black_stabilizer: 50`    |
| `0xFE` | gamma preset: `02` mode 1 (gamma 2.0), `03` mode 2 (2.2), `04` mode 3 (2.4), `13` mode 4 (2.6)                                                     | `x03`                  | `gamma_mode: mode-2`      |

**Never write to this monitor without the owner's word.** An input switch over DDC/CI (`0x60`) is what the owner of an LG 38WN95CP-W was trying when the monitor stopped answering every computer while its own menu still worked ([ddcutil issue 419](https://github.com/rockowitz/ddcutil/issues/419), open since 2024-05-19; LG's support offered a mainboard exchange and its site lists no firmware for that model). `0xE4 00` reset that monitor's usage counter to zero when it was written later in the same thread, a master factory reset. On the 49U950A-W a write of `1` to `0xEB` locks the OSD joystick, and `0x69` ignores writes. Nothing in these reports blames a read.

## Firmware (2026-12-15)

The monitor reports firmware level `3.2` (VCP `0xC9`). There is nothing to update it with:

- LG documents one path, its OnScreen Control application over USB: "To update the monitor software (firmware), connect your monitor using a USB cable (USB A to C, USB A to B, USB C to C, Thunderbolt)" ([LG help library](https://www.lg.com/sa_en/support/product-support/troubleshoot/help-library/cs-CT52000037-20153819322127/), read 2026-12-15). This monitor has no USB port: its connectors are two HDMI, one DisplayPort and a headphone jack.
- LG's [Indian help library](https://www.lg.com/in/support/product-support/troubleshoot/help-library/cs-CT52006899-20155181425809/) closes the other two doors (read 2026-12-15 by the research pass; the US page answers 403 to a client that is not a browser): OnScreen Control "is only available on certain models. Check your owner's manual to see if your monitor is supported"; "If [OnScreen Control] is not listed in the monitor driver downloads, your monitor may not support the app"; and "Can I update the firmware using only an HDMI or DP cable? A. No. In addition to an HDMI or DP cable for video output, you must also connect a USB cable (e.g., USB-A to USB-C, USB-A to USB-B, USB-C to USB-C, or Thunderbolt) for data communication to update the firmware." The 32UL500-W support page lists no OnScreen Control.
- It is one of LG's 32" budget 4K line (the EDID name "LG HDR 4K" is shared across it). The product pages of the [32UL500-W](https://www.lg.com/us/monitors/lg-32ul500-w-4k-uhd-monitor) and the [32UR500-B](https://www.lg.com/ca_en/monitors/uhd-4k-5k/32ur500-b/) list no USB; the [32UL500-W support page](https://www.lg.com/us/support/product/lg-32UL500-W.AUS) lists a manual, a software guide and a Windows driver named `LG_HDR_4K.zip` after this EDID name, and no firmware. LG's other support pages, which need a browser session this host cannot fake, were not read.
- The other two ways are opening the case and reading the firmware chip with a programmer ([one owner's dump of an LG 29WK600, board and chip named](https://github.com/E-AhrixOne/LG-29WK600-firmware-dump)), and [`rtdflash`](https://github.com/naorunaoru/rtdflash), which drives some Realtek scaler boards over a USB-to-DDC bridge and documents no LG of this kind.

The service menu is the one place on the monitor itself that may name its firmware, and it was not opened: it needs a hand at the monitor and a look at its screen. The procedure for models with a joystick ([factory-reset.com](https://factory-reset.com/wiki/LG_Monitor_Service_Menu)): power off, press the joystick left, left, left, right, power on by pressing the joystick, press it once more and choose "Menu" instead of the normal settings menu. The page says of the button models that the factory service mode shows "product model, manufacturer date, F-ENGINE chipset version, lcd panel number and etc."; it does not say a firmware version is among them.

The television updates from its own menu or from an `.epk` file. What was and was not found about its firmware, its hotel mode and reading it over the network was researched on 2026-12-15; the research note (`docs/research/2026-12-15_lg-displays-firmware-and-telemetry.md`) is referenced here but has not landed in the tree yet.

## Unit shape

- `wantedBy = multi-user.target`; `startLimitBurst = 5`, `startLimitIntervalSec = 300`; `onFailure` = `notify-failure@%n.service`.
- `DynamicUser` with `SupplementaryGroups = [ "i2c" ]`: the sampler is never root. The group and the `/dev/i2c-*` permissions come from `hardware.i2c.enable`, which the module asserts when any display has `ddc = true`.
- `harden { MemoryMax = "64M"; }` (ProtectSystem full, ProtectHome, NoNewPrivileges, empty capability set), `serviceDefaults { }` (Restart always, RestartSec 5s), `ioTier.background`.
- `RuntimeDirectory = display-telemetry` (`/run/display-telemetry`, mode 0755), `CacheDirectory = display-telemetry`, `UMask = 0022`: the file is 0644, which is how the `hass` user reads it.
- `WatchdogSec = 2min` with `NotifyAccess = "all"`; the sampler sends `WATCHDOG=1` after every sample from a forked `systemd-notify`. A sample is seconds, so two minutes of silence is a wedged sampler: systemd stops it, the restart policy brings it back, and the failure lands in the same `onFailure` toast as a crash. **A ping from a forked command is accepted only under `NotifyAccess = "all"`.** Under the default (`main`) and under `exec` the service manager drops it, and the unit is killed at every timeout: 48 times between 2026-12-14 22:30 and 2026-12-15 03:41, through three deploys whose units were `active`. Five transient units at 04:33 on 2026-12-15 (15 s watchdog, 52 s each): a forked `systemd-notify WATCHDOG=1` is killed under `exec` (1 timeout, 2447 pings sent) and survives under `all` (0 timeouts, 7344 pings); a child-sent `WATCHDOG_PID` changes nothing. Three more at 04:37 under `all`: a 5 s cadence survives, a 14 s gap survives, a 16 s gap is killed 15 s after the last ping, so the limit is the configured one and never shrinks to the ping interval. An assertion in the module fails the eval when the setting is dropped (`sampler-notify-access-dropped` in `scripts/negative-test-lints.sh`).
- Two root `ExecStartPre` lines run before the sampler: `udevadm control --reload` and `udevadm trigger --action=change --subsystem-match=i2c-dev`. udev applies a rule when an event fires for the device, so a generation that adds or changes the i2c rule leaves the device nodes that already exist as they were (root, 0600) until a reboot. That is how the first deploy of this sampler could not open the bus (generation 1055). The nodes belong to the subsystem `i2c-dev`; `i2c` names the adapters.
- Proven in the unit's sandbox shape on the real monitor (2026-12-14, a transient unit with every key of `harden`, as root because the live system had no `i2c` group yet): one sample in 1.1 s with all eight readings, and the standby sample above.

## Waking the television (2026-12-20)

The set sleeps in standby and is never shut down, and Home Assistant can wake it with a magic packet while **Turn On Via WiFi** is on in the set's own network settings. That switch was `false` from the factory and is `true` since 2026-12-20 18:10 CET, set as root over SSH on the owner's order of that day, through the set's settings service (it files the switch under the category `network`, beside the Wi-Fi and the wired connection):

```bash
ssh -tt root@television.home.lan "luna-send -n 1 luna://com.webos.settingsservice/setSystemSettings '{\"category\":\"network\",\"settings\":{\"wolwowlOnOff\":\"true\"}}'"
ssh -tt root@television.home.lan "luna-send -n 1 luna://com.webos.settingsservice/getSystemSettings '{\"category\":\"network\",\"keys\":[\"wolwowlOnOff\"]}'"
ssh -tt root@television.home.lan "iw phy phy0 wowlan show"
```

The read answers `"settings":{"wolwowlOnOff":"true"}`, `/var/luna/preferences/network` holds `"wolwowlOnOff":"true"`, and `iw` answers `WoWLAN is enabled: * wake up on magic packet`. The same call with `"false"` switches it off again. `luna-send` needs a terminal (`ssh -tt`) and, as root, no `-a`; a call for the key alone (`{"key":"wolwowlOnOff"}`) answers "There is no matched result from DB". The setting is the set's to lose: a reset or a firmware update may set it back, and then the button below sends packets that nothing hears. The set answers nothing in standby, so nothing reports that.

**What was measured** (the set switched off through Home Assistant, then magic packets from evo-x2 to its Wi-Fi address `dc:03:98:77:85:f8`, the address of its `wlan0`; its `eth0` is not connected):

| Run | Turn-off | Out of reach                                       | Packet   | Answering again             | The set's own log (`/var/log/bootd.log`)                                    |
| --- | -------- | -------------------------------------------------- | -------- | --------------------------- | --------------------------------------------------------------------------- |
| 1   | 18:18:46 | 18:19:54 (it answered ping and SSH until 18:19:42) | 18:19:54 | not until 18:20:52 at least | no wake named                                                               |
| 1   |          |                                                    | 18:22:25 | 18:22:38                    | `Prepare Resume` with `"reason": "wakeOnWiFi"`, to the second of the packet |
| 2   | 18:27:38 | 18:27:54                                           | 18:34:27 | 18:34:32                    | `Prepare Resume`, `reason(wakeOnWiFi)`                                      |

A packet sent ten seconds after the set left the network did not wake it once; a packet sent minutes later woke it within five seconds, twice. The cause of the first miss is not established, nor is a kernel start of the set at 18:21:36 during that standby. Read a failed wake as failed only after a minute, and press the button again. Which form of the packet woke the set was not separated: the tests sent every form at once (broadcast and unicast, ports 9 and 7).

In standby with the switch on:

- the set answers nothing on the network (no ARP, ping, SSH on 22, or the pairing port 3000), and `media_player.television` reads `off`, then `unavailable` within about 20 seconds;
- its hot-plug line for this host stays asserted: `DP-2` read connected in every probe of both standby windows (2.5 and 4.5 minutes), where it read disconnected during the standby of 2026-12-19 with the switch off. niri keeps the output, so the desktop still extends onto the dark screen, and the kernel's view no longer tells `showing` from standby: `sensor.tv_state` reads the set's media player for it (the table above).

**In Home Assistant** `script.turn_on_television` (declared with the display sensors, `services.home-assistant.displays`) sends four magic packets to `tvMac`, to both broadcast addresses on the two wake-on-LAN ports, twice with three seconds between. It is the tile "Turn on TV" of the Overview and the button "Turn on" of the Energy cost dashboard. `media_player.television` has no turn-on of its own: the `webostv` integration offers a trigger ("TV turn on requested") for an automation that needs the device id the pairing hands out at run time, and the entity reads `unavailable` while the set sleeps.

**Proof after a deploy**: switch the set off through Home Assistant, wait a minute, run `script.turn_on_television` once, then read the cause from the set:

```bash
ssh -tt root@television.home.lan "grep -E 'Prepare Resume' /var/log/bootd.log | tail -2"
```

`reason(wakeOnWiFi)` means the packet woke it; `remoteKey` means the remote did. The log's timestamps are the set's own monotonic seconds, not wall time.

## Monitoring

- Unit state through `services.integration.display-telemetry` (`monitored = true`): system-health reports state, restarts and crash loops.
- Staleness is the consumer's check: Home Assistant turns every display sensor `unavailable` once the sample is older than 90 s, so a dead sampler shows on the dashboard instead of passing old readings off as current ones.
- After a deploy, §29 of `scripts/post-deploy-check.sh` reads four things and FAILs on each: the unit not active, the sample older than 120 s (the watchdog limit), a display whose `ddc_error` is `permission` or `no-bus`, and a template error in Home Assistant's journal since its start. A silent display is a WARN. The verdict table is fixture-tested by `scripts/test-post-deploy-display-telemetry.sh` (flake check `post-deploy-display-telemetry-selftest`), with a mutation leg for the age check.
- Two deploys of this sampler passed every earlier check with its data path dead: generation 1055 (watchdog kill loop, bus not open) and 1056 to 1058 (a template in Home Assistant that fails at render, [home-assistant.md](./home-assistant.md)). Nothing read the unit's timeouts, the `ddc_error` of the sample or Home Assistant's journal. §29 exists for those three.

## Verify

```bash
systemctl status display-telemetry.service                                  # active (running)
cat /run/display-telemetry/telemetry.json | jq .                            # a fresh sample
jq '.measured_at' /run/display-telemetry/telemetry.json                     # within 15 s of `date +%s`
journalctl -u display-telemetry -n 20                                       # one line per DDC/CI change, no sample spam
getent group i2c                                                            # the group exists after hardware.i2c.enable
ls -l /dev/i2c-10                                                           # crw-rw----+ root i2c
id -nG lars | tr ' ' '\n' | grep -x i2c                                      # lars is in it (in a session started after the deploy)
ddcutil --bus 10 getvcp 10 D6 --brief                                       # as lars, without sudo
./scripts/post-deploy-check.sh --section-29-only                             # the whole section, with its own verdict
systemctl show display-telemetry.service -p NotifyAccess -p NRestarts       # NotifyAccess=all, NRestarts=0
journalctl -u display-telemetry -b --no-pager | grep -c 'Watchdog timeout'  # 0
```

## Traps

- **`i2c` in `extraGroups` created nothing.** `platforms/nixos/system/configuration.nix` listed `"i2c"` for lars since 2026-10, but no module created the group, so membership was silently ignored, `/dev/i2c-*` stayed `root root 0600`, every unprivileged `ddcutil` call failed `EACCES`, and the niri brightness keys (`ddcutil setvcp 10 + 10 || brightnessctl set +5%`, `platforms/nixos/desktop/niri-wrapped.nix`) always took the `brightnessctl` branch. Fixed 2026-12-14 with `hardware.i2c.enable = true` (creates the group and the `70-i2c.rules` udev rule, `GROUP="i2c", MODE="660"`). The membership applies to sessions started after the deploy; a shell that was open before keeps its old groups.
- `/sys/class/drm/*/edid` reports a size of 0 whether or not it holds an EDID: `test -s` is false for a display that is connected. The sampler reads the bytes instead.
- A `local` with the same name as a global array replaces it for the whole function: the sampler's first run iterated over the string `{}` instead of the display list. The accumulating JSON is `collected`; the list stays `displays`.
- Nix: `lib.concatMapStringsSep` takes a list, and an attrset of displays is a map. `lib.mapAttrsToList` first.
- **`systemctl is-active` says `active` for a unit that is being killed every two minutes.** The restart policy brings it back inside five seconds, so a look at the state sees `active (running)` and `NRestarts` climbing. The count is the evidence: `systemctl show display-telemetry.service -p NRestarts` and `journalctl -u display-telemetry | grep -c 'Watchdog timeout'`. Three deploys on the night of 2026-12-14/15 were called good on the state alone.
- **`udevadm trigger --action=add --subsystem-match=i2c` is a no-op for the device nodes.** Run at 04:0x on 2026-12-15: rc 0, nodes unchanged. The nodes belong to `i2c-dev`, and udev needs the rules reloaded first (`udevadm control --reload`). The activation script of a generation reloads neither (read in `/run/current-system/activate`, snippet `udevd`, for generation 1055).
- **`tv.home.lan` is a Caddy site of this host, not the television.** It resolves to evo-x2 (192.168.1.150); ports 3000, 3001 and 8080 there are this host's services. The television is `television.home.lan` at 192.168.1.10 (the record `television` of `platforms/common/dns-local.nix`, since 2026-12-19; before that it had no name in the local zone). It was read there by ARP on 2026-12-14, with 3000 and 3001 open, off the network from 2026-12-15 04:24, and on the Wi-Fi again since 2026-12-18.
- **`absent` does not mean the set is off.** The television was on for six hours on 2026-12-19 and read `absent` the whole time: its own power log (`/var/log/bootd.log`, read over SSH) has it `Active` from 17:24:35 until its auto-off (`reason(autoOff)`) at 23:31:52, and `sensor.tv_state` turned `showing` at 23:32:20, after its HDMI 2 input (this host's DP-2) was selected at about 23:32:11. The set evidently asserts the hot-plug line of an input only while that input is selected, so for it `on another input` and `unplugged` read `absent`. Until 2026-12-19 `off` did too, and the states `other-input`, `silent` and `unreadable` cannot be reached for it; `asleep` can since the next day ("Waking the television"). Its power-off is a suspend with Quick Start+ on (watched on 2026-12-19 for the auto-off: `Request Power Off`, then `Request Suspend`, then `state(Suspend)`): the next start is an instant boot from a snapshot (the log starts with `Snapshot=YES` and a new uptime), and the set answers nothing on the network while it is off (no ARP, ping or TCP on 22 and 3000 from evo-x2 between 21:06 and 23:26 on 2026-12-19; the same on 2026-12-20 in two standby windows). `wolwowlOnOff`, its wake-on-Wi-Fi switch, was `false` until 2026-12-20 18:10 and is `true` since.
- **Home Assistant starts before the sampler after a deploy** (08:57:52 against 08:57:59 on 2026-12-15). For those seconds the sample file does not exist and the display sensors are `unavailable`. The templates take an empty sample without an error since the fix of 2026-12-15; before it the journal took an error line per poll for as long as the file was missing.
