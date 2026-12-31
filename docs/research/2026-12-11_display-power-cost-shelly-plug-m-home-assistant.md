# Running both displays 24/7: what it costs, and the meter that replaces the estimate

**Date:** 2026-12-11
**Decision:** **ADOPT** Home Assistant for one job: meter the display behind the Shelly Plug M Gen3 and price its energy (in tree: `modules/nixos/services/home-assistant.nix`, runbook [../services/home-assistant.md](../services/home-assistant.md)). This reverses the "NOT ADOPTED" of [the 2026-12-10 fit review](2026-12-10_home-assistant-fit-nest-audio-open-software-review.md), whose premise (no physical device in the fleet) stopped holding when the plug arrived.
**Scope:** evo-x2 only.
**Status of the numbers:** the cost figures below are label and spec-sheet figures, not measurements. The plug measures the real draw once it is wired up; section 4 says how to read the answer from Home Assistant.

Source labels: **[live]** read or run in this session from the named source; **[agent]** reported by a research subagent and not re-read first hand; **[record]** from the previous session's probes of the live host.

## 1. The question

Owner, 2026-12-11: "I want Home Assistant to control a Shelly Plug M Gen3 (white), smart plug with power metering (max 13 A / 3000 W). The goal is (one of my 2) LG monitors should be monitored with it. I want to know how much it would cost me to run BOTH 24/7 instead of leaving one of them in auto turnoff after X hours mode."

Two deliverables: the meter (Home Assistant plus the plug), and the answer (cost of both displays 24/7 against one of them in auto-off).

## 2. The two displays

|                     | Display A                                                                                                                         | Display B                                                                                    |
| ------------------- | --------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------- |
| What the host sees  | `DP-1`: 31.5" LG 4K HDR monitor, EDID name "LG HDR 4K", product code 0x7824, 70 x 40 cm panel, built week 10 of 2025 **[record]** | `DP-2`: EDID name "LG TV SSCR2", `disconnected` (off) when read **[record]**                 |
| Model               | **Not confirmed.** It matches the LG 32UL500 class (31.5" 4K HDR); no source maps EDID code 0x7824 to a model **[agent]**         | LG 65UP75003LF (65" TV, 2021, LED LCD), per the fleet docs and the EU registration below     |
| Power, on           | 37 W typical (spec table of the LG 32UL500 manual) **[live]**                                                                     | 136 W on-mode SDR, 162 W on-mode HDR (EU energy label, EPREL registration 463838) **[live]** |
| Power, standby      | 0.5 W **[live]**                                                                                                                  | 0.5 W standby, 2.0 W networked standby **[live]**                                            |
| Energy label        | 38 kWh/1000h (SDR) and 49 kWh/1000h (HDR), class G; the page prints these two values without their SDR/HDR labels **[live]**      | class G; 148 kWh a year at 3 h a day **[live]**                                              |
| Conflicting figures | One price-comparison site's search snippet says 50 W typical for the 32UL500-W **[agent]**, not read at the source                | None found                                                                                   |

**First live reading of the plug** (2026-12-11 21:30, read over the plug's local RPC while it was still in setup mode; its switch is named "LG Monitor 1 (left)"): **24.7 W**, 245.3 V, 0.134 A, 16.97 kWh since it was first powered on. One reading at the desktop, not a measurement over time, and it is not recorded which of the two displays sat behind it beyond that name; 24.7 W fits the 31.5" monitor at its picture settings and is far from the 65" TV. Three more readings the same evening (21:44 to 21:47, after the plug's relay had been switched off by a reboot and back on): 24.6 to 24.8 W.

A third figure exists for neither display: the owner's real brightness setting, signal and content decide the draw. EU label on-mode power is measured with a standard test signal at the default picture settings.

## 3. The estimate

Price: **1.10 PLN per kWh** all-in (energy plus distribution and per-kWh fees, VAT included), the owner's figure (2026-12-11). The operators' URE-approved 2026 tariffs span about 0.97 to 1.10 PLN **[agent]**, so this is the top of the range. Month = 730.5 h, year = 8766 h.

Cost of running a display 24/7:

| Display                                          | Power  | kWh a day | PLN a day | kWh a month | PLN a month | kWh a year | PLN a year |
| ------------------------------------------------ | ------ | --------- | --------- | ----------- | ----------- | ---------- | ---------- |
| LG 65UP75003LF (65" TV), SDR figure              | 136 W  | 3.26      | 3.59      | 99          | **109**     | 1192       | **1311**   |
| LG 65UP75003LF (65" TV), HDR figure              | 162 W  | 3.89      | 4.28      | 118         | **130**     | 1420       | **1562**   |
| LG 31.5" monitor, 32UL500-class figure           | 37 W   | 0.89      | 0.98      | 27          | **30**      | 324        | **357**    |
| LG 31.5" monitor, first live reading of the plug | 24.7 W | 0.59      | 0.65      | 18          | **20**      | 216        | **238**    |
| Both (TV SDR figure plus monitor at 37 W)        | 173 W  | 4.15      | 4.57      | 126         | **139**     | 1517       | **1668**   |

What the off state costs:

| State                                    | Power | PLN a month | PLN a year |
| ---------------------------------------- | ----- | ----------- | ---------- |
| Standby (label figure, both displays)    | 0.5 W | 0.40        | 4.8        |
| Networked standby (label figure, TV)     | 2.0 W | 1.61        | 19.3       |
| The plug itself (upper bound, below 1 W) | 1.0 W | 0.80        | 9.6        |

Extra cost of 24/7 against auto-off, for the display that turns off today. "On today" is how many hours it runs before the auto-off or the owner switches it off; the rest of the day it is in standby (0.5 W, subtracted).

| On today | Extra hours | TV at 136 W: PLN a day | a month | a year | TV at 162 W: a month | a year | Monitor at 37 W: PLN a day | a month | a year |
| -------- | ----------- | ---------------------- | ------- | ------ | -------------------- | ------ | -------------------------- | ------- | ------ |
| 4 h      | +20 h       | 2.98                   | 91      | 1089   | 108                  | 1298   | 0.80                       | 24      | 293    |
| 8 h      | +16 h       | 2.38                   | 73      | 871    | 87                   | 1038   | 0.64                       | 20      | 235    |
| 12 h     | +12 h       | 1.79                   | 54      | 653    | 65                   | 779    | 0.48                       | 15      | 176    |
| 16 h     | +8 h        | 1.19                   | 36      | 436    | 43                   | 519    | 0.32                       | 10      | 117    |
| 20 h     | +4 h        | 0.60                   | 18      | 218    | 22                   | 260    | 0.16                       | 5       | 59     |

Rule of thumb: every extra hour per day of the TV costs 0.15 PLN, which is **4.6 PLN a month**; every extra hour per day of the 31.5" monitor costs 0.04 PLN at the spec-sheet figure, which is **1.2 PLN a month** (0.83 at the 24.7 W reading). Leaving a display in standby instead costs under 2 PLN a month, so the whole difference is the on-power times the extra hours.

One check of the arithmetic through the same formula: 136 W x 730.5 h = 99.35 kWh, x 1.10 = 109.3 PLN a month, the figure in the table.

## 4. Reading the answer off the plug

The estimate has three unknowns: which display is in auto-off and after how many hours, how many hours it is on today, and what each display really draws in the owner's picture settings. The plug removes the third and measures the other two over time.

- Put the plug on the display that is in auto-off mode. Read `sensor.metered_plug_power` (W) while that display is in each state: desktop idle, SDR video, HDR video, standby.
- `sensor.metered_plug_cost_per_day_at_current_power` and `sensor.metered_plug_cost_per_month_at_current_power` give the 24/7 cost of whatever is behind the plug right now, at the price in the "Electricity price" helper.
- The cost of the auto-off state is the power reading in standby times the hours it stands by (the table above: under 2 PLN a month).
- After a day or more, `sensor.metered_plug_energy_daily` and `sensor.metered_plug_cost_today` hold what the display really used, and the monthly cycle the month so far.

## 5. What was built

- Home Assistant 2026.12.1 from the locked nixpkgs, `hass.home.lan`, loopback only behind Caddy, configuration.yaml rendered from Nix, with a build-time gate that runs Home Assistant's own config check over the rendered file. The runbook holds the units, the sensors, the formulas, the owner steps and the traps: [../services/home-assistant.md](../services/home-assistant.md).
- The Shelly integration over local RPC (Wi-Fi). Matter, Bluetooth and MQTT of the plug are not used.
- Six template sensors and three utility-meter cycles, listed in the runbook.

Why the nixpkgs module and not HA OS: the Home Assistant project supports HA OS and Container only, and HA OS needs a hypervisor this host does not run. The owner asked for Home Assistant; the install form is a doctrine exception, recorded in the runbook.

## 6. Limits of this research

- The monitor's model is unconfirmed, so its power figures are those of the 32UL500 class, not of a verified unit. The EDID gives no model name.
- No display was measured. Every power figure is a label or spec-sheet figure.
- "Auto turnoff after X hours": the successor model's manual (LG UQ7500) documents "Auto Power Off after 4 Hours" under General > System > Additional Settings **[agent]**; no source was found for the UP7500 itself, and X is the owner's setting.
- Home Assistant 2026.12.1 pins orjson 3.13.0 **[live]**; 2026.12.2 replaced orjson after disclosed vulnerabilities. The exposure and the bump trigger are in the runbook's Security section.

## 7. Sources

| Fact                                                                                                                                                   | Source                                                                                                                                                                                             | Label                                                              |
| ------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------ |
| LG 65UP75003LF: 136 W SDR, 162 W HDR, 0.5 W standby, 2.0 W networked standby, class G, 148 kWh a year at 3 h a day, EPREL 463838, on market 2021-03-18 | <https://eprel.info/product.php?group=electronicdisplays&reg=463838&m=lg-electronics-65up75003lf> (unofficial mirror of the EU database; the page itself says the official label is authoritative) | [live] fetched 2026-12-11                                          |
| Same figures on the manufacturer's page ("Pobór mocy w SDR kWh/1000h: 136")                                                                            | <https://www.lg.com/pl/telewizory-i-soundbary/uhd-4k/65up75003lf/>                                                                                                                                 | [agent]; a direct fetch of the page returned its script shell only |
| LG 32UL500: "Power consumption (typical) 37 W", "Power consumption (standby) 0.5 W", 38 kWh, 49 kWh, scale A to G                                      | <https://www.manua.ls/lg/32ul500/manual> (specs tab; the page names no source for its specs)                                                                                                       | [live] fetched 2026-12-11                                          |
| 32UL500-W "50 W (Typical)"                                                                                                                             | <https://mobilespecs.net/monitor/LG/LG_32UL500-W_32.html>                                                                                                                                          | [agent], search snippet only                                       |
| "Auto Power Off after 4 Hours"                                                                                                                         | <https://www.manualslib.com/manual/3532559/Lg-Uq7500.html> (successor model)                                                                                                                       | [agent]                                                            |
| EDID of both displays                                                                                                                                  | the live host, 2026-12-11 (previous session)                                                                                                                                                       | [record]                                                           |
| Electricity price: 1.10 PLN/kWh used (owner's figure), range 0.97 to 1.10 by operator                                                                  | research subagent on URE-approved 2026 tariffs                                                                                                                                                     | [agent]                                                            |
| Shelly Plug M Gen3: 13 A / 3000 W, V/A/W/Wh metering, under 1 W own use, Wi-Fi 2.4 GHz plus BLE, Matter over Wi-Fi, RPC at `/rpc`                      | research subagent on the Shelly knowledge base, 2026-12-11                                                                                                                                         | [agent]                                                            |
| Home Assistant 2026.12.2: "Use meteorjson as a drop-in replacement for orjson"                                                                         | `gh api repos/home-assistant/core/releases/tags/2026.12.2`, published 2026-12-10T20:30:43Z                                                                                                         | [live]                                                             |
| orjson vulnerabilities disclosed, 2026.12.2 is the hotfix, HA Link remote access disabled for 2026.12.1 and older                                      | <https://community.home-assistant.io/t/update-home-assistant-to-2026-12-2-to-fix-a-security-vulnerability/1039130> (quotes the Discord announcement and names the Trail of Bits write-up)          | [live] fetched 2026-12-11                                          |
| orjson==3.13.0 is the pin of the nixpkgs package                                                                                                       | `homeassistant/package_constraints.txt` inside `/nix/store/9l5w3vib8hy4slahpx1paz0vr4bk5mh0-homeassistant-2026.12.1`                                                                               | [live]                                                             |
