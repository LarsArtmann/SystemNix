# Home Assistant (meters the display behind the Shelly Plug M Gen3 and prices its energy)

**Module:** `modules/nixos/services/home-assistant.nix` (`services.home-assistant`, enabled in `platforms/nixos/system/configuration.nix`)
**Package:** nixpkgs `home-assistant` 2026.12.1 (the locked nixpkgs) with the `default_config`, `shelly` and `energy` components
**Listen:** `127.0.0.1:8117` (`lib/ports.nix` `home-assistant`; upstream's 8123 belongs to signoz-clickhouse-http on this host)
**Web:** `https://hass.home.lan` (plain vHost: Home Assistant signs users in itself)
**State:** `/var/lib/hass` (the `hass` user's home, `0700`): owner account, the Shelly config entry, history, the utility-meter cycle totals. Regenerable in minutes; not in the offsite Borg set.
**Live:** since generation 1045 (unit start 2026-12-13 00:10:26). Not onboarded: the owner account and the plug's config entry are still to be made (How to use it, steps 1 to 3).
**Research:** [../research/2026-12-11_display-power-cost-shelly-plug-m-home-assistant.md](../research/2026-12-11_display-power-cost-shelly-plug-m-home-assistant.md) (cost answer and sources), [../research/2026-12-10_home-assistant-fit-nest-audio-open-software-review.md](../research/2026-12-10_home-assistant-fit-nest-audio-open-software-review.md) (fit review)

## What it is and why

The owner asked what it costs to run both LG displays of evo-x2 around the clock instead of leaving one in its auto-off mode, and bought a Shelly Plug M Gen3 (13 A / 3000 W, V/A/W/Wh metering) to measure it. Home Assistant reads the plug over the LAN and turns its kWh into PLN. That is its only job; nothing else is automated through it.

It runs on the nixpkgs module `services.home-assistant`, which is upstream's "Core" install form. The Home Assistant project supports HA OS and Container only (it dropped Core at the end of 2025), and HA OS needs a hypervisor this host does not run. This is a doctrine exception the owner asked for: the cost is that upstream support pages assume HA OS.

The research note above holds the label-figure answer at 1.10 PLN per kWh: about 109 PLN a month for the 65" TV and 30 PLN a month for the 31.5" monitor at its spec-sheet figure (20 at the plug's first reading of 24.7 W) to run around the clock, standby under 2 PLN a month. The plug replaces those figures with the real draw.

## Units

| Unit | Runs as | Role |
| ---- | ------- | ---- |
| `home-assistant.service` | `hass` (system user, home `/var/lib/hass`) | The server. Sandbox is upstream's (`ProtectSystem=strict`, `ProtectHome=yes`, `DevicePolicy=closed`, `SystemCallFilter=@system-service` without the privileged group, `CAP_NET_ADMIN` + `CAP_NET_RAW` because upstream files shelly under its Bluetooth users, which also switches `hardware.bluetooth` on). This module adds `MemoryMax=1G`, `MemoryHigh=819M`, `Restart=always` after 5 s, a start limit of 5 in 300 s and `OnFailure=notify-failure@`. Upstream's `ExecStartPre` symlinks `/etc/home-assistant/configuration.yaml` into `/var/lib/hass/`. This module appends a `preStart` step that copies `/etc/home-assistant/http-store.json` to `/var/lib/hass/.storage/http` when that file does not exist yet, so only at the first start. |

`configuration.yaml` is rendered from `services.home-assistant.config` in the module. Everything that does not depend on the plug's entity ids is declarative; the owner account and the plug's config entry are made in the UI once and live in `/var/lib/hass`.

Live on generation 1045 (read 00:19 to 00:57 on 2026-12-13, under the post-switch I/O storm): one process from the start (`NRestarts` 0), `MemoryCurrent` 346 to 407 MB of the 1 GiB, `memory.events` `high`, `max`, `oom` all 0, `CapEff` `0000000000003000`, `NoNewPrivs` 1, the listener on `127.0.0.1:8117` only at +9, +26 and +37 minutes (the seeded HTTP store holds past the five-minute trial), `/manifest.json` 200, `/auth/providers` 400 `onboarding_required`, the same through Caddy. The journal carries no `Setup failed`, `Invalid config`, `Pending HTTP config` or `not confirmed` line; its 10 `ERROR` lines are the flow noise described under Measured. No alert for it reached the Gatus alert relay in that hour.

The HTTP settings (loopback bind, port, forwarded-for handling) are not in that YAML. Home Assistant keeps them in its own store, `/var/lib/hass/.storage/http`, and reads YAML there only once, as a trial (see Traps). The module renders that store file with Home Assistant's own store code at build time (`/etc/home-assistant/http-store.json`) and the unit copies it into place at its first start. From then on Home Assistant owns the file; to apply changed settings from Nix again: stop the unit, delete `/var/lib/hass/.storage/http`, start.

## The sensors

All of them exist from the first boot. Their entity ids come from their names.

| Entity | Unit | Formula |
| ------ | ---- | ------- |
| `sensor.metered_plug_power` | W | Per Shelly device, the sum of its sensors with device class `power`; then the sum over the devices. `unknown` until a device reports a number. |
| `sensor.metered_plug_energy` | kWh | Per Shelly device, the largest reading among its sensors with device class `energy` (one Shelly switch exposes three: consumed energy, returned energy and a disabled second consumed counter); then the sum over the devices. `total_increasing`. `unknown` until a device reports a number. |
| `sensor.metered_plug_energy_hourly`, `sensor.metered_plug_energy_daily`, `sensor.metered_plug_energy_monthly` | kWh | `utility_meter` cycles of the energy sum. They count from the moment Home Assistant first sees the source (they start at 0, not at the plug's lifetime counter) and keep their value across restarts. `unknown` until the source changes the first time. |
| `sensor.metered_plug_cost_today` | PLN | Daily kWh x price. |
| `sensor.metered_plug_cost_this_month` | PLN | Monthly kWh x price. |
| `sensor.metered_plug_cost_per_day_at_current_power` | PLN | W x 24 / 1000 x price: what the load costs per day if it never switches off. |
| `sensor.metered_plug_cost_per_month_at_current_power` | PLN | W x 730.5 / 1000 x price (the mean month). |
| `input_number.electricity_price` | PLN/kWh | The price. Initial value `services.home-assistant.energyPrice` (1.10, the owner's figure of 2026-12-11: the top of the range of variable all-in prices of a Polish household tariff); the owner edits it in the UI. |

Until the plug is added, the power, energy and cost sensors are `unknown` (generations up to 1046 showed 0.0 there); the cycle meters are `unknown` until the source changes the first time.

The templates find the plug through the entity registry, not through `integration_entities()`. A template on `integration_entities('shelly')` references no entity until the integration is set up, so Home Assistant renders it once and never again, and the sensors read 0.0 for as long as the instance runs (reproduced twice with the real plug on 2026-12-13 on the templates of generations 1045 and 1046). The templates walk `states.sensor`, keep every sensor whose config entry has the domain `shelly`, and group them by device. The build-time gate refuses `integration_entities(` in the rendered YAML, and it loads every integration named in `extraComponents` the way a config flow does, so an integration that the YAML does not name but the owner adds in the UI still has to import (both legs in `scripts/negative-test-lints.sh`).

## How to use it

First start, owner steps (about five minutes):

1. Open `https://hass.home.lan` and create the owner account (name, username, password). Until then the instance is not on boarded: the frontend loads and `/auth/providers` answers 400 `onboarding_required`. Do this first; the instance is reachable from the whole LAN.
2. Put the plug on the Wi-Fi (2.4 GHz): join the `ShellyPlugMG3-…` network and use its setup page at `http://192.168.33.1`, or send the same settings as one RPC call (see Traps: while the plug retries a network it cannot join, the page loses saves). Give the plug a fixed address, `192.168.1.153` (static on the plug: `192.168.1.153`, mask `255.255.255.0`, gateway `192.168.1.1`, DNS `192.168.1.53`); the low range of this LAN is where the router hands out DHCP addresses. Matter, Bluetooth and MQTT of the plug are not used.
3. In Home Assistant: Settings > Devices & services. The plug shows up under Discovered; confirm it. If it does not: Add integration, search Shelly, host `192.168.1.153`.
4. Check the price: Settings > Devices & services > Helpers > "Electricity price".
5. Read the values under Developer Tools > States with the filter `metered`.

Answering the cost question with the plug:

- Put the plug on the display that is in auto-off mode. Read `sensor.metered_plug_power` in each state of that display (desktop idle, SDR video, HDR video, standby).
- `sensor.metered_plug_cost_per_day_at_current_power` and `sensor.metered_plug_cost_per_month_at_current_power` are the 24/7 cost of whatever is behind the plug at that moment.
- After a day, `sensor.metered_plug_cost_today` is what the display really cost; the monthly cycle is the month so far.

## Measured (2026-12-11)

All on evo-x2 with the nixpkgs package at the locked revision.

| Probe | Result |
| ----- | ------ |
| Build-time gate, pristine config, HA 2026.12.1 | Green (2026-12-12, after the rewrite described under Traps; the 2026-12-11 builds were green in 22 s too). `failures` and `log_warnings` empty. Six components validated: `default_config`, `homeassistant`, `input_number`, `lovelace`, `template`, `utility_meter`; nine unmet pins listed under `version_skew`. |
| Gate against mutations (HA 2026.11.3, the lock of the morning) | Fails on all seven: an unknown key in a template sensor (logged only), a `utility_meter` cycle that does not exist (collected warning), an unknown integration (general warning), a wrong `http.server_port` type (collected error), an unknown `device_class`, a Jinja syntax error, an unknown key on the cost sensor. |
| Gate against mutations (HA 2026.12.1, 2026-12-12) | Fails on four classes, one build leg each in `scripts/negative-test-lints.sh` (group `homeassistant`, 12 of 12 green): an unknown key in a template sensor (`homeassistant.config (ERROR): Invalid config for 'template'`), a `utility_meter` cycle that does not exist (`utility_meter: Invalid config for 'utility_meter' at configuration.yaml`), `country: XX` (`homeassistant: Invalid config for 'homeassistant' at configuration.yaml`), and the gate with its pin tolerance removed (`utility_meter: configuration.yaml names this component and the config check did not validate it`). |
| Transient unit with the evaluated sandbox keys, HA 2026.12.1, as user `lars` | Listening on `127.0.0.1:8117` after 5 to 6 s; `CapEff`, `CapBnd` and `CapAmb` all `0000000000003000`; `NoNewPrivs=1`; `memory.events` `high`, `max`, `oom` all 0; `MemoryCurrent` 530 to 620 MB after 25 s, page cache included. `/` 200 with `<title>Home Assistant</title>`, `/manifest.json` 200, `/auth/providers` 400 `onboarding_required`. |
| Journal of that unit | No `Setup failed`, no Bluetooth permission error (the two capabilities are granted). Noise at every start: `Skipping pip installation of required modules` (the `--skip-pip` wrapper), `zlib_ng and isal are not available`, `Lovelace is running in storage mode`, and `Error occurred loading flow for integration …: No module named …` for `apple_tv`, `cast` and `husqvarna_automower_ble` when a matching device is on the LAN (their Python packages are not in this build; nothing to fix). Also five `Error doing job: Task exception was never retrieved` lines in the first 90 seconds of a start (cause not investigated). |
| The same unit with the seeded HTTP store, held from 21:30 to 21:44 | One process throughout (`MainPID` 968666, `NRestarts` 0), listener on `127.0.0.1:8117` at +330 s of the hold, no `Pending HTTP config` line in 232 journal lines, `/auth/providers` 400 at the end. A seeded instance does not enter the trial below. |
| The deployed unit, generation 1045, 2026-12-13 | Started 00:10:26; the numbers under Units. `/` is a 302 to `/onboarding.html` for a client that does not follow redirects (200 with the title behind it); `/manifest.json` 200; `/auth/providers` 400. The smoke battery reads the last two, because its probes do not follow redirects. |
| The deployed instance's entity list, 2026-12-13 04:25 (`/var/lib/hass/.storage/core.restore_state`, read as root; the REST API needs the account the owner has not made yet) | The ten entities of this module exist: `input_number.electricity_price` 1.1 PLN/kWh; `sensor.metered_plug_power` 0.0 W and `sensor.metered_plug_energy` 0.0 kWh (0 until the plug is added); the four cost sensors 0.0 PLN; `metered_plug_energy_hourly` 0, `_daily` and `_monthly` `unknown` (no source change yet). The hourly meter wrote its state at 04:00, so the `utility_meter` cycles run. One repair issue is registered: the orjson alert of 2026.12.1 (Security). |
| `http:` block in the YAML instead, empty store, port 18117, run as user `lars` | Listening on `127.0.0.1:18117` at +150 s and +300 s; the store holds the block as `pending` (port 18117) beside `stable` port 8123. At 21:52:02, five minutes after the http component loaded: `Pending HTTP config was not confirmed within 0:05:00; reverting to the stable config and restarting`, `pending.error` `not_promoted`. No listener on 18117 afterwards; the process ended by itself (8123 is taken on this host). |
| No `http:` block and no store | Starts on the built-in default: `Failed to create HTTP server at port 8123 … address already in use`, frontend does not load, recovery mode, exits. |
| The first gate's blind spot | The check skips any integration whose exact package pin is unmet, and with it `utility_meter` on this build (`cronsim` 2.9 deployed against the 2.8 pin). The first version of this gate tolerated the warning that announces the skip, so it validated neither `utility_meter` nor `default_config`, and a `utility_meter` cycle that does not exist passed the build (2026-12-11, leg `component-warning`). Nothing in `default_config`'s tree is missing on this build: 59 integrations, nine unmet pins, every package present at another version (`pymicro-vad` 1.0.2, `cronsim` 2.9, `habluetooth` 7.2.2, `PyTurboJPEG` 2.6.1, `openai` 3.14.1, `file-read-backwards` 3.2.0, `matter-ble-proxy` 1.6.1, `SQLAlchemy` 2.0.54, `numpy` 2.5.4). Since 2026-12-12 the gate counts a package present at any version as installed, as the unit itself does with `--skip-pip`, and fails when the check did not validate a component the YAML names. |

The arithmetic of the cost sensors was proven with two fake Shelly-style sensors (21.5 W, 0.423 kWh, price 1.04), on 2026.11.3 and again on 2026.12.1: power 21.5, energy 0.423, cost per day 0.54, cost per month 16.33. On 2026.12.1 the three cycle meters read `unknown` four seconds after the fake source appeared and 0.077 after the fake energy grew to 0.5 kWh (the growth, not the total), with cost today and this month 0.08: a cycle meter starts at 0 at the first change of its source (`start()` in the `utility_meter` sensor).

## Security

- **Home Assistant 2026.12.1 pins orjson 3.13.0, and orjson has disclosed critical vulnerabilities.** The hotfix is Home Assistant 2026.12.2 (2026-12-10), which replaced orjson with meteorjson; Nabu Casa switched its remote-access service off for 2026.12.1 and older. The locked nixpkgs carries 2026.12.1, so the bump is a nixpkgs lock move (row in `docs/todo/services.md`). Exploitation needs attacker-influenced JSON, and this instance is on the LAN only, behind its own login. Onboard right after the first start, as step 1 above says.
- The server binds loopback only. Caddy is the only way in; `use_x_forwarded_for` with loopback as the only trusted proxy keeps every client on its own address. Five assertions in the module fail the eval when the bind, the port, the proxies or the `shelly` component change, or when an `http` block returns to the YAML.
- Home Assistant signs users in itself, so the vHost is plain (like Forgejo or Miniflux). It is not a Pocket ID client.
- An anonymous `/api/` call is answered with 401 and nothing else, but see the traps: it is logged as a failed login.

## Monitoring

- Gatus "Home Assistant": `/` answers 200 with `<title>Home Assistant</title>` in under 2 s, every 60 s.
- Gatus "Home Assistant Backend": `/auth/providers` answers under 500 in under 2 s. It is 400 until onboarding and 200 after; Caddy's 502 is the failure it is for.
- `OnFailure=notify-failure@` raises a Discord toast when the unit fails. No Prometheus metrics: Home Assistant has none without its `prometheus` component.

## Traps

- **An `http:` block in the YAML is a five-minute trial on Home Assistant 2026.12, not a setting.** At the first start the http component copies the block into `/var/lib/hass/.storage/http` as `pending` and keeps the built-in default (`0.0.0.0:8123`) as `stable`; the server runs with the YAML values until an admin confirms them in the UI. Nobody confirms a headless instance: after 5:00 it logs `Pending HTTP config was not confirmed within 0:05:00; reverting to the stable config and restarting`, marks the block `not_promoted` and never applies it again (`http/config.py`: `async_migrate_yaml`, `async_schedule_revert_to_stable`, `AUTO_REVERT_DELAY`; measured 2026-12-11 21:47 to 21:52, table above). On this host the revert lands on 8123, which signoz-clickhouse-http holds, so the instance comes up dead in recovery mode. The module therefore keeps the HTTP settings out of the YAML: it renders a store file with Home Assistant's own store code (`httpStore`: our values as `stable`, no `pending`, the YAML migration marked done), the unit's `preStart` seeds it at the first start, and an assertion refuses an `http` block in `services.home-assistant.config`. Changed settings reach an existing instance only through the re-seed described under Units. Home Assistant removes the YAML form in 2027.2; the store is the form that stays.
- **An anonymous `/api/` call is not a probe.** The http component's ban middleware logs every 401 as `Login attempt or request with invalid authentication` and raises a "Login attempt failed" notification in the UI. A check that calls `/api/` every minute fills the UI and the journal with that. With `login_attempts_threshold` set, the same requests ban the client address; the default is no threshold and no ban (2026.12.1).
- **`hass --script check_config` cannot run from the nixpkgs package**: it insists on installing `colorlog` at one exact upstream pin through pip/uv before it starts. The build-time gate calls the same function, `homeassistant.scripts.check_config.check`, and its installer is a stub.
- **The check reports a rejected config three ways**: collected errors, collected warnings keyed by the component, and `Invalid config for …` lines it only logs (the template schema does that). A gate that reads the errors alone is green on a typo that switches every sensor off; the first version of this gate was (2026-12-11). The gate fails on all three and on a named component the check skipped, and is pinned by four build legs in `scripts/negative-test-lints.sh`.
- **nixpkgs ships some component packages at another version than Home Assistant's pin.** The check then refuses to process the component and says so in one general warning. The gate answers the pin check as met when the deployed package carries the package at any version (what the unit does with `--skip-pip`), so the component is still validated; it lists those pins under `version_skew` and fails when a package is missing altogether. A gate that only tolerates the warning validates nothing behind it (the first version here, 2026-12-11 to 2026-12-12).
- `/api/discovery_info` answers 404 on this version. `/` answers 302 (`/onboarding.html` before onboarding) to a client that does not follow redirects, so plain `curl` prints 302 where a browser shows the page; the token-free probes that answer directly are `/manifest.json` and `/auth/providers`.
- **The plug's relay after a reboot follows its power-on behaviour.** This unit came with `match input`, so its relay was OFF after a reboot at 21:38:31 on 2026-12-11 and the display went black (`Shelly.GetStatus`: `output: false`, `source: init`). It is ON now (`Switch.SetConfig` with `{"id": 0, "config": {"initial_state": "on"}}`, no restart needed), so a reboot can no longer switch the display off. What rebooted the plug was not determined (`reset_reason` 4).
- **Shelly RPC shape (firmware 1.8.99):** `POST http://<plug>/rpc` with `{"id": 1, "method": "Shelly.GetStatus"}`. The component keys carry their index (`"switch:0"`, not `switch` then `0`), and `Switch.SetConfig` wraps its fields in `config`; a wrong shape answers `-103 Missing or bad argument`. Never send `Switch.Set` from a probe: it is the relay.
- **Provisioning the plug from its web page can lose the save while it retries a network.** The plug retries a stored network it cannot join every eleven seconds, and its setup network leaves the air for about four seconds each time. On 2026-12-11 five Wi-Fi passwords that the page reported as saved never reached the plug: `sys.cfg_rev` in `Shelly.GetStatus` stayed at 5, while any `WiFi.SetConfig` moves it (measured the same evening: 5 to 6, back to 7). Send the settings as one retried `WiFi.SetConfig` (the `sta` object carries `ssid`, `pass`, `enable`, `is_open`, `ipv4mode`, `ip`, `netmask`, `gw`, `nameserver`), then read `cfg_rev` back. Such a change needs no restart and the plug reconnects by itself; `Shelly.Reboot` is optional.
- Jinja binds `| filter` tighter than `*`: a cost template needs the whole product in parentheses before `| round(2)`.
- Caddy dials `localhost:8117` and the server binds `127.0.0.1` only; that works, but a second listener on `::1` would not be reached.
- A transient-unit probe of this unit must pass its command on the `systemd-run` command line: `ProtectHome=yes` also hides `/run/user`, and `PrivateTmp=yes` hides `/tmp`, so a launcher file under either dies with exit status 203 (`EXEC`, "No such file or directory"). Inside such a unit `cp` needs its absolute path, and `SystemCallFilter` must be passed as two properties.

## Verify by hand

From a repo script (not from an agent shell: `curl` and `systemctl` are blocked there):

```bash
systemctl is-active home-assistant.service
ss -ltnp | grep ':8117 '                     # 127.0.0.1:8117 only
journalctl -u home-assistant -n 50 --no-pager  # no "Setup failed", no "Invalid config"
curl -s -L -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8117/                  # 200 (without -L it is 302)
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8117/manifest.json            # 200
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8117/auth/providers     # 400 before onboarding, 200 after
curl -s -o /dev/null -w '%{http_code}\n' https://hass.home.lan/                  # 200 through Caddy
curl -s -o /dev/null -w '%{http_code}\n' https://hass.home.lan/auth/providers     # the same through Caddy
curl -s -X POST http://192.168.1.153/rpc -H 'Content-Type: application/json' \
  -d '{"id":1,"method":"Shelly.GetStatus"}' | grep -o '"output":[a-z]*'   # true: the plug's relay is on
```

The entity states without an account: Home Assistant's REST API needs the owner's token, but `/var/lib/hass/.storage/core.restore_state` holds every entity the instance created, readable as root: `sudo python3 -c 'import json,sys; [print(s["state"]["entity_id"], s["state"]["state"]) for s in json.load(open(sys.argv[1]))["data"]]' /var/lib/hass/.storage/core.restore_state | grep metered`. After onboarding the UI is the way: Developer Tools > States, filter `metered`.

The build-time gate alone: `nix build --no-link -L '.#nixosConfigurations.evo-x2.config.services.home-assistant.configCheck'`; its build log ends with the JSON report. To probe a change to the gate or to a mutation of the YAML without a build: the derivation runs `PYTHONPATH=<the package's pythonPath> <python with homeassistant>/bin/python <the script> <a directory holding configuration.yaml>` (both paths are in `nix derivation show` of the gate's derivation), which takes about 15 seconds by hand.

## Rollback

`services.home-assistant.enable = false` in `platforms/nixos/system/configuration.nix`, then deploy. `/var/lib/hass` and the `hass` user stay behind; remove the directory by hand when the deployment is over for good.
