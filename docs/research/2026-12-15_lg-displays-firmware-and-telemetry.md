# LG displays on evo-x2: firmware, and what else the monitor can tell Home Assistant

**Date:** 2026-12-15 (completed 2026-12-16)
**Decision:** **NO UPDATE for the monitor** (LG offers no firmware for it and documents no path without a USB port, which it does not have); **read more from it over DDC/CI, read only** (in tree: `modules/nixos/services/display-telemetry.nix` and `_display-telemetry-scripts.nix`, runbook [../services/display-telemetry.md](../services/display-telemetry.md)); the television stays untouched until the owner answers three questions (section 6).
**Scope:** evo-x2 only. Monitor on `DP-1` (LG, EDID name "LG HDR 4K", firmware level 3.2), television on `DP-2` (LG 65UP75003LF).

Source labels: **[live]** read or run first hand in these sessions from the named source; **[agent]** reported by a research subagent and not re-read first hand; **[record]** from the earlier probes of the live host (reports of 2026-12-15, 03:12 and 12:27).

## 1. The question

Owner, 2026-12-14: "How could we update the fireware on my LG monitors? How could we get more data from the LG monitor into Homeassistant?" Then, for the television: "hacking mode (on my OWN devices?)".

## 2. Monitor firmware: there is nothing to install

| Finding | Label | Source |
| --- | --- | --- |
| LG's documented path is its OnScreen Control application over USB: "To update the monitor software (firmware), connect your monitor using a USB cable (USB A to C, USB A to B, USB C to C, Thunderbolt)" | **[agent]** | [LG help library](https://www.lg.com/sa_en/support/product-support/troubleshoot/help-library/cs-CT52000037-20153819322127/) (the US version of the article answers 403 to a client that is not a browser) |
| "Can I update the firmware using only an HDMI or DP cable? A. No. In addition to an HDMI or DP cable for video output, you must also connect a USB cable ... for data communication to update the firmware." Also: OnScreen Control "is only available on certain models", and "If [OnScreen Control] is not listed in the monitor driver downloads, your monitor may not support the app." | **[agent]** | [LG help library, India](https://www.lg.com/in/support/product-support/troubleshoot/help-library/cs-CT52006899-20155181425809/) |
| This monitor has no USB port: its capability string and EDID describe two HDMI inputs, one DisplayPort and a headphone jack | **[record]** | `ddcutil capabilities`, [display-telemetry.md](../services/display-telemetry.md) |
| It belongs to LG's 32" budget 4K line (the EDID name is shared). The product pages of the two candidates name no USB: ports "HDMI / DisplayPort / Headphone" | **[live]** | [32UL500-W](https://www.lg.com/us/monitors/lg-32ul500-w-4k-uhd-monitor), [32UR500-B](https://www.lg.com/ca_en/monitors/uhd-4k-5k/32ur500-b/) |
| The 32UL500-W support page lists a software guide, the owner's manual and one Windows driver, `LG_HDR_4K.zip` (1702K, 07/06/2023), named after this monitor's EDID name. No firmware, no OnScreen Control | **[live]** | [LG support, 32UL500-W.AUS](https://www.lg.com/us/support/product/lg-32UL500-W.AUS) |
| LG's other support pages need a browser session: a headless browser on this host gets Akamai's "Access Denied" page | **[live]** | `~/.cache/lg-monitor/lg-uk-support-dom.html` |
| An owner of an LG 38WN95CP-W asked LG for firmware files: "they only wanted to help get my mainboard replaced", and "the support website doesnt list one for this monitor" | **[live]** | [ddcutil issue 419](https://github.com/rockowitz/ddcutil/issues/419) |
| The community ways in: open the case and read the SPI chip with a programmer (a 29WK600 dump with board and chip named); `rtdflash` over a USB-to-DDC bridge for some Realtek scaler boards | **[agent]** | [E-AhrixOne/LG-29WK600-firmware-dump](https://github.com/E-AhrixOne/LG-29WK600-firmware-dump), [naorunaoru/rtdflash](https://github.com/naorunaoru/rtdflash) |
| The firmware level is readable without any of that: VCP `0xC9` answers `3.2` | **[live]** | `ddcutil getvcp C9`, published as `sensor.monitor_firmware` |

The service menu is the one place on the monitor that may name its firmware; it was not opened (a hand at the monitor and a look at its screen). [factory-reset.com](https://factory-reset.com/wiki/LG_Monitor_Service_Menu) **[live]**: power off, press the joystick left, left, left, right, power on by pressing the joystick, press it once more and choose "Menu". Of the button models the page says the factory service mode shows "product model, manufacturer date, F-ENGINE chipset version, lcd panel number and etc."; it does not say a firmware version is among them.

## 3. More data from the monitor: what DDC/CI gives

Everything below is a read. The sampler never writes a VCP feature.

| What | How | State |
| --- | --- | --- |
| Power mode, brightness, input, volume, mute, colour preset, usage hours, firmware level | the eight MCCS features `0xD6 0x10 0x60 0x62 0x8D 0x14 0xC0 0xC9` | live since generation 1055 (2026-12-14) |
| Picture mode, energy saving, response time, Adaptive-Sync, black stabilizer, gamma mode | LG's own codes `0x15 0xF6 0xF7 0xF8 0xF9 0xFE`; none of them is in the capability string, all six answer | live since generation 1056 (2026-12-15) |
| Why a read gave nothing (`ddc_error`: `permission`, `no-bus`, `timeout`, `partial`, `silent`) | classified from ddcutil's output | live since generation 1056 |
| What the monitor does with this host's picture (`showing`, `asleep`, `other-input`, `unreadable`, `silent`, `blank`, `absent`) | `sensor.monitor_state`, from the kernel's view and the DDC/CI answer | renders since generation 1061 (generations 1056 to 1060 shipped a template that failed at render, [display-telemetry.md](../services/display-telemetry.md)) |

The names of the LG codes follow Christian Weiske's table of the 49U950A-W **[live]** ([cweiske.de](https://cweiske.de/protocols/lg-49U950A-W.htm), read 2026-12-15): `0x15` picture mode, `0xF6` SMART ENERGY SAVING, `0xF7` response time, `0xF8` Adaptive-Sync, `0xF9` black stabilizer, `0xFE` gamma preset. They are that monitor's names; this monitor's OSD was not compared with them. The table also lists `0xD7` (PBP/PIP), `0x55` (KVM switch), `0x45` (picture mode list) and `0xAF` (a running counter), which this monitor does not advertise and which were not probed one by one.

### What is not read, and why

- **Writes.** An input switch over DDC/CI is what the owner of an LG 38WN95CP-W was trying when the monitor stopped answering every computer while its own menu still worked **[live]** ([ddcutil issue 419](https://github.com/rockowitz/ddcutil/issues/419), open since 2024-05-19). A later write in that thread, `setvcp 0xE4 0x00`, reset the usage counter to zero. On the 49U950A-W a write of `1` to `0xEB` locks the joystick **[live]** (cweiske). Brightness and standby would be the two useful writes (standby through `0xD6`, against 24.7 W measured standby draw). They wait for the owner's word. **Corrected 2026-12-16:** the 24.7 W were no standby draw. The plug's recorder shows the monitor's standby at 0.0 W (2026-12-15 18:04 to 2026-12-16 02:42, DDC `off`), and 22.2, 24.7 and 43.5 W at brightness 20, 30 and 100 while it showed a picture: the ten hours of 2026-12-14 were the monitor on all night. A standby write has no saving behind it; brightness is the one write with a use.
- **Codes between `0x00` and `0xFF` that this monitor does not name.** Weiske's monitor answers "unsupported" for all others. On this monitor `0xFD`, `0xFF` and `0xB2` were not readable and `0xE4` to `0xEB` and `0xEF` answered values of unknown meaning, when the LG-specific codes were probed on 2026-12-15 **[record]** (report of 12:27). A sweep over all 256 was not made.
- **A usage counter that is not "hours showing".** VCP `0xC0` rose by two in ten hours of 2026-12-14 in which the monitor showed a picture for under two **[record]**. Hours showing are counted in Home Assistant from `monitor_state`.

## 4. Television: firmware and the network

| Finding | Label | Source |
| --- | --- | --- |
| The television (LG 65UP75003LF, webOS 6, 2021) updates from its menu (Settings, General, About This TV, Check for Updates) or from an `.epk` file on USB | **[agent]** | LG help library, "How to update your LG TV software" |
| LG's list of firmware files for it is served by a session-tokened API: `POST https://www.lg.com/ncms/eu/api/v1/support/proxy/retrieveManualSoftwareList?locale=UK` with `{"csSalesCode":"65UP75003LF.AEKQ"}`. Not read: the token is minted in the owner's browser | **[live]** (the request shape, from the support page's script) | [LG support, 65UP75003LF.AEKQ](https://www.lg.com/uk/support/product-support/cs-65UP75003LF.AEKQ/) |
| Reading it over the network (the `webostv` integration, SSAP on ports 3000 and 3001) begins with a pairing prompt on the television's screen: "To begin with enable LG Connect Apps feature in Network settings of the TV" | **[live]** | [Home Assistant webostv docs](https://www.home-assistant.io/integrations/webostv/) |
| Wake-on-LAN needs "Settings > General > Mobile TV On > Turn On Via WiFi" (models from 2017) | **[live]** | the same page |
| The owner keeps the television off every network (ruling of 2026-12-16), so the network path is not used. Without a network the cable is the only way in, and this host has no HDMI CEC adapter: `ls /dev/cec*` and `/sys/class/cec/` are empty, at 16:50 on 2026-12-16 with the link down and again on 2026-12-18 at 06:10 with the television on and showing (`card1-DP-2` `connected`, `enabled`, `dpms On`), although the kernel's `cec` module is loaded through amdgpu; and the television's DDC/CI does not answer on that link (`ddcutil detect`, bus 11: the EDID reads, then `DDC communication failed`). Bluetooth, probed on 2026-12-18 with the television on and nothing paired (`bluetoothctl scan`, three runs of 20 to 30 s): it broadcasts its name as `[LG] webOS TV UP75003LF` (so the model is the LG 65UP75003LF, webOS 6, 2021; the cable's EDID says `LG TV SSCR2`, product code 0x0001, week 1 of 2021) in two ways. Classic Bluetooth: a public address, class audio-card, services Audio Sink (`0x110b`), A/V Remote Control (`0x110e`) and PnP, so a computer can pair and send sound to it and nothing more. Bluetooth Low Energy: a rotating address with LG's own service `0000feb9-0000-1000-8000-00805f9b34fb` and manufacturer data of LG Electronics (company id 0x00C4 in the Bluetooth SIG's list), a beacon that can be heard without pairing; a search of public code on Sourcegraph found nothing that speaks that service (one query, 0 matches; a second timed out), so it is undocumented here. Whether it broadcasts whenever it is on was not observed (three scans in one hour). A USB CEC adapter would add power state, volume and input over the HDMI cable | **[live]** | owner's ruling; reports of 2026-12-16, 08:30, amendment, and of 2026-12-18, 06:10 |
| The television answered on 192.168.1.10, ports 3000 and 3001 open, on 2026-12-14; it has been off the network since 2026-12-15 04:24 (no ARP entry) | **[record]** | report of 2026-12-15, 12:27 |
| Rooting is documented. Of `faultmanager`: "Works on webOS 4.0 and up, including webOS 9. As of January 2025, no patched firmware exists." Of the risk: "Rooting your TV via software methods is generally safe, and having no consequences even if it fails. However, reckless changes to the system can brick your TV". Which firmware versions of this television it reaches is a lookup by model and version (CanI.RootMy.TV) | **[live]** (read 2026-12-16) | [webosbrew, Rooting](https://www.webosbrew.org/rooting/) |
| **Hotel mode.** No official LG document says that "Check for updates" is hidden or that automatic updates are off in hotel mode. What is documented: hotel deployments push firmware through the installer menu (TV Manager, SW Update, an `.epk` on USB) or through Pro:Centric; the European installer menu opens with the settings key held until the channel banner, then 1105 and OK (North America: 9876). The owner's manual of the UP75003LF documents no hotel mode | **[agent]** | [thecloudportal](https://docs.thecloudportal.com/screens/install-webos), [uniguest](https://docs.uniguest.com/screens/install-webos-us), [LG installation manual](https://gscs-b2c.lge.com/downloadFile?fileId=ncj32P2CKuvGLTmrrHXtA), [wikiHow](https://www.wikihow.com/Display-the-Secret-Menu-in-LG-TVs) |
| "Hospitality firmware does not auto-update over the internet" is industry lore, not an LG statement (the page that says it also claims hotel mode is unavailable on consumer sets, which the installer menu contradicts) | **[agent]** | [iBeeQ](https://ibeeq.com/knowledge-base/hotel-mode-tv/) |

## 5. What was built, and what was found on the way

- The sampler and its Home Assistant sensors ([display-telemetry.md](../services/display-telemetry.md)), live since generation 1055.
- Four defects found and fixed between 2026-12-14 22:31 and 2026-12-16, none of them visible to the checks that passed at the time: a watchdog kill loop (a ping from a forked command is accepted only under `NotifyAccess = "all"`), an i2c bus the sampler could not open (a new udev rule does not reach device nodes that exist), a template that fails at render (a filter written as a Jinja test; the build-time gate never renders a template), and a telemetry sensor that logged an error per poll while the sample file was missing.
- The post-deploy battery of six deploys of 2026-12-15 stopped at the cvagent leg and never reached §25 to §29: `journalctl --grep` exits 1 when nothing matches, and that status ended the script (found 2026-12-16 02:48; three journal reads guarded, pinned by a fixture test).

## 6. Limits of this research, and what needs the owner

- The monitor's exact model is not confirmed (no source maps EDID product code 0x7824 to a model name).
- LG's firmware list for the television and the monitor's other regional support pages were not read (browser session).
- The television was off the network throughout; nothing was read from it.
- Three questions to the owner: may the sampler write to the monitor (brightness, standby)? Should the television be paired with Home Assistant (a prompt on its screen)? Is "Check for updates" visible in the television's menu, and which firmware version does it report?

## 7. Sources

- LG help library, monitor firmware: [sa_en](https://www.lg.com/sa_en/support/product-support/troubleshoot/help-library/cs-CT52000037-20153819322127/), [in](https://www.lg.com/in/support/product-support/troubleshoot/help-library/cs-CT52006899-20155181425809/)
- LG product pages: [32UL500-W](https://www.lg.com/us/monitors/lg-32ul500-w-4k-uhd-monitor), [32UR500-B](https://www.lg.com/ca_en/monitors/uhd-4k-5k/32ur500-b/)
- LG support: [32UL500-W.AUS](https://www.lg.com/us/support/product/lg-32UL500-W.AUS), [65UP75003LF.AEKQ](https://www.lg.com/uk/support/product-support/cs-65UP75003LF.AEKQ/)
- [cweiske.de: LG 49U950A-W](https://cweiske.de/protocols/lg-49U950A-W.htm)
- [ddcutil issue 419, Bricked LG Monitor](https://github.com/rockowitz/ddcutil/issues/419), [issue 276, preset monitor profiles for LG](https://github.com/rockowitz/ddcutil/issues/276)
- [factory-reset.com: LG monitor service menu](https://factory-reset.com/wiki/LG_Monitor_Service_Menu)
- [E-AhrixOne/LG-29WK600-firmware-dump](https://github.com/E-AhrixOne/LG-29WK600-firmware-dump), [naorunaoru/rtdflash](https://github.com/naorunaoru/rtdflash), [linuxhw/EDID](https://github.com/linuxhw/EDID)
- [Home Assistant: LG webOS TV](https://www.home-assistant.io/integrations/webostv/)
- [webosbrew: Rooting](https://www.webosbrew.org/rooting/), [webosbrew Dev Mode](https://www.webosbrew.org/devmode/)
- Hotel mode: [thecloudportal](https://docs.thecloudportal.com/screens/install-webos), [uniguest](https://docs.uniguest.com/screens/install-webos-us), [LG Installation Manual](https://gscs-b2c.lge.com/downloadFile?fileId=ncj32P2CKuvGLTmrrHXtA), [LG UV770H Commercial Mode Setup Guide](https://www.lg.com/us/business/download/resources/BT00001837/206-4323_UV770H_Comm_Mode_Setup_Rev_D.pdf), [wikiHow](https://www.wikihow.com/Display-the-Secret-Menu-in-LG-TVs), [iBeeQ](https://ibeeq.com/knowledge-base/hotel-mode-tv/), [UP75003LF owner's manual](https://www.manua.ls/lg/43up75003lf/manual)
