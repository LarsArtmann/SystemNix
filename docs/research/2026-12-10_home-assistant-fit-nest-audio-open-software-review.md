# Home Assistant fit review and the open-software state of the Nest Audio

Question (owner, 2026-12-10): what should Home Assistant be used for in this fleet, and has anyone open-sourced or reverse-engineered the Google Nest Audio software? Research only: nothing was installed, no module was written, no device was changed. The owner decision is open: which physical devices, if any, should be sensed or switched.

## Verdicts

1. **Home Assistant has no job in this fleet today. Do not install it.** It is a state machine for physical devices, and the tracked tree and the LAN show none (section 1). Server-side automation, dashboards and alerting are already owned by Nix, Gatus, SigNoz and PapDashboard, in a declarative form Home Assistant does not offer. It earns its place only when a physical device exists (section 3), and the supported install path is then a VM or spare hardware, not a Nix module (section 4).
2. **The Nest Audio's proprietary software is closed, and nobody has opened it.** No root, exploit or custom OS for this speaker turned up (section 5). What is open: the source Google publishes itself to meet its licenses, the Cast protocol, which drives the speaker from outside, and replacement boards, which exist for its smaller siblings and not for this model.

## Sources and how each fact was checked

Every claim below carries one of these labels.

- **[live]** read from a live source on 2026-12-10: the official Home Assistant pages (version banner 2026.12.1), the GitHub REST API through `gh api`, Google's Nest open-source README, the nixpkgs source copy `/nix/store/yf44frizb9xn8yv9fwr6qnrhq7880sxg-59pnz1gpkii5dk7yqicznp9b4rxcnp63-source` (the copy the Valkey note of 2026-12-07 cites as pinned), and read-only LAN probes from evo-x2.
- **[agent]** read by a web search agent from the cited page, not opened in this session.
- **[record]** a document in this repository (path given), not re-verified against the live system.

Repository state at authoring: `0fcbee1d6`. The pinned nixpkgs revision in `flake.lock` is `2786a2a72088`; its source copy was not located in the store by lock hash, so the package-presence claims rest on the 2026-12-07 copy above. The NixOS module set was listed in all 47 nixpkgs copies present.

## 1. What the fleet has today

- **No Home Assistant footprint** [record]: the tracked tree mentions it twice in passing, the `homeassistant` integration group of Hermes, not enabled (`docs/services/hermes.md`), and the paperless sensors listed in `docs/research/2026-10-02_paperless-ngx-ai-internet-sweep.md`.
- **No smart-home device in the tree** [live]: `rg -i -o` over the tracked tree, excluding `docs/status` and HTML, for philips, tado, homematic, deconz, zigbee, z-wave, homekit, tuya, shelly, esphome, alexa, google home, smart home, home automation and thread border returned 7 hits, all prose in research, archive and planning documents. No module and no device configuration.
- **No UPS, no ntfy, no VM host** [live]: the tree has no `apcupsd` and no `nut-server`; ntfy appears only in decision and research lines (4 hits), with the open queue row "Hub CI failure alert channel for ALERT_WEBHOOK_URL"; nothing under `platforms`, `modules`, `systems` or `lib` configures libvirt, qemu, virt-install or podman. Docker was removed 2026-10-08 [record, AGENTS.md].
- **LAN inventory, 2026-10-29** [record, `docs/reviews/2026-10-29_19-40_router-configuration-review.md` section 1.5]: an unidentified gateway-class device at .16, the Pixel 6 MAC at .29, a MacBook Air at .62, one Google device at .122, four devices with randomized MACs.
- **LAN neighbors live** [live, `/proc/net/arp`, 03:10 CET]: the router at .1, the Google device's MAC (`ac:67:84:0c:8a:61`, the same as the review's .122 row) now at .15, a device at .16 with a different MAC from the review's, the Pixel 6 MAC now at .22, one randomized MAC at .35, and rpi3-dns at .151 and .53. An absent entry proves nothing; the cache holds only recently contacted hosts.
- **The Google device is a Cast audio device** [live]: TCP 8009 accepts a connection; 8008 accepts one and returns an empty body to a plain-HTTP `GET /setup/eureka_info`; the 8443 handshake presents a Google Cast certificate issued by "Chromecast ICA 23 (Audio Assist 7)". The model name was not read, so "it is the Nest Audio" rests on the two records below. Its address changed across the three records: .150 (2025-12), .122 (2026-10-29), .15 (live).
- **mDNS discovery untested** [live]: `avahi-browse` is not installed on evo-x2. The 2025-12 history records discovery failing [record, `docs/archive/AUDIO_CASTING_HISTORY.md`].
- **Own casting history** [record, same file]: fcast and Google Cast are different protocols; the conclusion was "Bluetooth is the native, simple, reliable approach", with the streaming scripts untested and Bluetooth not yet configured at the time. `platforms/nixos/hardware/bluetooth.nix` enables the Bluetooth audio roles and names the Nest Audio in a comment.
- **First setup needs Google** [agent, Google support page]: the Google Home app, a Google account and internet. [agent] Bluetooth playback works offline on an already set-up speaker (tested by How-To Geek on a Nest Hub; the article says the same applies to Assistant speakers).
- **Discovery and control are LAN-only** [agent, PyChromecast]: mDNS, then TCP 8009. Whether a speaker stays castable with the internet blocked for good was not found. [agent, snippet] A Home Assistant community thread reports TTS and media casting to a Nest Audio failing while other Cast devices work; the thread itself was not read.

## 2. Home Assistant facts

| Fact | Value | Source |
| --- | --- | --- |
| Current release | 2026.12.1, released 2026-12-07 | [live] home page |
| Scope and governance | 1600+ integrations; a project of the Open Home Foundation, a non-profit; data stays local | [live] home page |
| Installation types | Two: Home Assistant OS (recommended, has apps) and Home Assistant Container (no apps; Thread and Z-Wave not supported out of the box) | [live] installation page |
| Core and Supervised | Deprecated May 2025, support ended with release 2025.12 | [agent] deprecation post |
| Login providers | Three built in: the local user table, trusted networks, a command-line hook. No OIDC or OAuth provider | [live] authentication providers page |
| Conversation agent, cloud | The OpenAI integration works only with the official OpenAI endpoint; the docs name OpenRouter as the alternative | [live] OpenAI integration page |
| Conversation agent, local | The Ollama integration takes a URL | [agent] Ollama integration page |
| Custom integrations | HACS is built in as the "Marketplace" since 2026.11 | [agent] hacs.xyz |
| Voice satellite software | `rhasspy/wyoming-satellite` is archived (last push 2026-01-24) and replaced by `OHF-Voice/linux-voice-assistant` (ESPHome protocol); the `wyoming-piper` and `wyoming-faster-whisper` servers are active | [live] GitHub |
| Google Cast integration | Requires PyChromecast 14.1.1, discovers `_googlecast._tcp.local.` over zeroconf, IoT class `local_polling` | [live] `home-assistant/core`, `cast/manifest.json` |
| NixOS modules in nixpkgs | `home-assistant` (options `configDir`, `configWritable`, `extraComponents`, `extraPackages`, `customComponents`, `lovelaceConfig`), `wyoming` (`faster-whisper`, `openwakeword`, `piper`, `satellite`), `esphome`, `zigbee2mqtt`, `zwave-js`, `zwave-js-ui`, `matter-server`, `openthread-border-router`, `evcc`, `homebridge`, `home-assistant-matter-hub`, `ebusd`, `matterjs-server`, `deye-dummycloud`, `govee2mqtt` | [live] store listing |
| Packages for the smaller ideas (section 6) | `go-chromecast`, `catt`, `pychromecast`, `ntfy-sh` (with its NixOS module), `home-assistant` under `pkgs/servers` | [live] store listing |

The NixOS module `services.home-assistant` installs the Core form.

## 3. Fit: where Home Assistant would earn its place

Ranked, best first.

| Use | Fit | Catch |
| --- | --- | --- |
| Homelab power metering with a metering plug on evo-x2 or the DAS | Real watts beside the PSI and IO-storm data, in the Energy dashboard | The plug's own HTTP or MQTT interface plus a textfile collector feeds SigNoz without Home Assistant |
| Home control: lights, heating, shutters, plugs | The one job nothing in this stack does; Zigbee, Thread or Z-Wave over one USB dongle | Only worth it if those devices are wanted |
| The Nest Audio as an announcement speaker | It becomes a media player that reads alerts and deploy results aloud with local TTS | Its address changes (section 1) and mDNS discovery is untested, so it needs a DHCP reservation or working discovery |
| Phone push with action buttons, home and away presence | The companion app covers both | For push alone, ntfy is right-sized and already named in the open alert-channel decision row |
| Local voice assistant | Assist with the Wyoming speech servers (Piper, faster-whisper), all in nixpkgs; Hermes has an optional Home Assistant integration, not enabled | A voice assistant with nothing to control is a toy, and the built-in path to a local model is the Ollama integration, which conflicts with the fleet rule that Ollama stays removed (AGENTS.md) |

Leave out:

- Server monitoring and dashboards: a weaker second SigNoz and Gatus.
- Read-only sensors for this fleet's own services, such as the paperless ones: PapDashboard already shows them.
- The app add-ons such as AdGuard: dnsblockd owns DNS.

## 4. Cost if adopted

- **Install path.** Container is out, because Docker is removed here and Container gets no apps. HA OS needs a hypervisor on evo-x2 (none is configured) or spare x86-64 hardware (kaby, never installed). The Pi 3 is below the minimum, which is a Pi 4 or 5 with 2 GB [live, installation page]. The NixOS module still exists, but staying on it means running an install type upstream no longer supports.
- **Doctrine exception.** Home Assistant edits most of its own configuration from the UI, and its user table is stored under `.storage` [live, providers page], so it would be an appliance OS that updates itself, not a Nix module.
- **Login.** Pocket ID can only sit in front as a Layer 2 proxy, with a second login owned by Home Assistant behind it.
- **Registry work.** Port, Gatus check, tile, vHost and runbook, as for every service.

## 5. The Nest Audio: what is open and what is not

- **Firmware: nothing found.** GitHub repository search on 2026-12-10 for "nest audio", "nest-audio", "nest audio firmware" and "nest audio root" returned no root, exploit, custom OS or firmware port for this speaker. Scope: repository name, description and topics only; no code search, no forum search.
- **Other Nest devices have real exploits.** `frederic/chipicopwn` (231 stars, MIT, 2022) is a U-Boot exploit for the Nest Hub (2nd gen), board "elaine": it breaks secure boot with a Raspberry Pi Pico on the USB port under the base and supports the factory firmware of 2020/12 and 2022/01 to 02. `frederic/elaine-bootimg` (61 stars) boots Ubuntu 22.04 there. Neither README mentions the Nest Audio. `exploiteers/NestDFUAttack` (91 stars, 2014 to 2017) is an older DFU-mode attack; its target device was not checked.
- **Google publishes part of the source itself.** [live] The README of Google's Nest open-source manifests has a "Nest Audio" section: "The open source manifests for Nest Audio releases can be found under nest_audio folder" (example `nest_audio/415414.xml`, fetched with `repo`), covering releases after October 2022. For its streaming products the same README names kernel and bootloader manifests; for the speakers it does not. [agent] Two decoded Nest Audio manifests (`415414`, `384934`) list GPL and LGPL userspace (alsa-lib, iptables, selinux, util-linux, zlib and others) and `chromium_src`, the Chromium-based base of the Cast system, and no kernel or bootloader project. What stays closed: the Assistant, Google's Cast receiver app and the firmware images.
- **Security research on the siblings.** [agent] Matt Kunze's 2021 findings on Google Home Mini and Nest Mini (patched, bounty paid): an attacker in Wi-Fi range could force the speaker into setup mode, link a rogue Google account without the Home app and run routines, including routing the microphone feed to a phone number. It is the only microphone access anyone has demonstrated, it went through Google's cloud, and it is closed. Hackaday's 2022 write-up of the Nest Hub secure-boot break matches the `chipicopwn` README.
- **Teardowns, leads only.** [agent, search snippets, not verified] An iFixit teardown of the Nest Audio exists, and TechInsights lists a Synaptics AS370 SoC with 1 GB DDR3 for it.
- **The Cast protocol is open and mature.** Senders: `home-assistant-libs/pychromecast` (2712 stars), `muammar/mkchromecast` (2359), `skorokithakis/catt` (3729), `vishen/go-chromecast` (985, "cli for Google Chromecast, Home devices and Cast Groups"). Protocol implementations: `thibauts/node-castv2` (792), `thibauts/node-castv2-client` (656), `ninjasphere/go-castv2` (79). Open receivers: `rgerganov/shanocast` (362, "Google Chromecast Reciever"), `emilsvennesson/vibecast` (24, Rust), `yukarikaname/openchromecast` (13, with a document on what was reverse-engineered). [agent] Stock Google sender apps reject open receivers because they check Google's own device certificate.
- **The hardware route is a board swap, and it exists for the Mini line only.**

| Repository | Stars | State on 2026-12-10 |
| --- | --- | --- |
| `justLV/onju-voice` | 1754 | "A hackable AI home assistant platform"; Nest Mini 2nd gen; description read |
| `justLV/onju-v2` | 350 | "Google Home mini jailbreak for conversational AI agents"; description read |
| `iMike78/nest-mini-drop-in-pcb` | 660 | Full KiCad design, CERN-OHL-S-2.0, 1 release. Its README: rev 3 schematic and PCB complete, "has not yet been validated on hardware"; first prototype batch in production; ESPHome config targets an earlier revision |
| `iMike78/home-mini-v1-drop-in-pcb` | 445 | Google Home Mini v1; description read |
| `iMike78/MiciMike-standalone-AI-firmware` | 5 | Standalone voice firmware for those boards; description read |
| `rauli2780/nest-audio-pcb` | 47 | Scaffold only: 19 tree entries with 12 files (docs, an ESPHome config, a BOM, a 2,950-byte schematic file), no board layout, an enclosure placeholder, measurements still "[Fill in after scan]"; 0 releases; 2 commits |
| `spandit69/nest-audio-pcb` | 4 | The same 19 entries; 0 releases; 3 commits |

- **Where the two scaffolds come from.** [agent] A Home Assistant community thread titled "Nest Audio drop-in PCB, open source replacement following the Mini's success" (the fetch returned 403).
- **Amazon's speakers, for contrast.** Software conversions exist there, per their descriptions: `Gamer92000/echo-dot-assist` (1903 stars) turns Echo Dot 2 and 3 into local Home Assistant voice satellites, `HuskerMinion/techo5` (1044) is open firmware for the Echo Show 5, `ygelfand/echolocal` (686) covers Echo Dot and Echo Show. None of these was read beyond the description.
- **Open speakers without a swap.** The Voice Preview Edition, the official open-hardware voice assistant (ESP32-S3 and XMOS, open firmware and design files) [agent], with its firmware `esphome/home-assistant-voice-pe` (793 stars); `OHF-Voice/linux-voice-assistant` (782 stars), the current satellite software; `rhasspy/wyoming-satellite` (1241 stars), archived.

Star counts were read on 2026-12-10.

## 6. Ideas, raw and unscheduled

- **A. Meter the homelab.** One metering plug on evo-x2 or the DAS, read over its local HTTP or MQTT interface by a textfile collector, gives watts next to the PSI data in SigNoz. Home Assistant is optional and only adds the Energy dashboard. Trigger: wanting that number.
- **B. Announcements to the Nest Audio without Home Assistant.** Two routes. Bluetooth: the archive's own conclusion; the speaker should appear as a PipeWire sink when paired (expected, not tested here). Cast: text to Piper (NixOS module `home-automation/wyoming/piper.nix`), serve the audio on loopback, cast the URL with `go-chromecast` or `pychromecast` (both in nixpkgs). The Cast route needs the speaker's address pinned by a DHCP reservation, or proof that mDNS discovery works on this LAN. Check first: a community report says TTS and media casting to a Nest Audio stopped working while other Cast devices kept working [agent, snippet]. Trigger: the first wanted spoken alert.
- **C. Phone push.** ntfy (package and NixOS module in nixpkgs) is the right-sized tool and is already a candidate in the open queue row "Hub CI failure alert channel for ALERT_WEBHOOK_URL". Trigger: the owner picks a channel.
- **D. Home Assistant, once a physical device exists.** Shape: HA OS in a VM on evo-x2, which needs a hypervisor first, or on bare metal on kaby. Trigger: the owner decides on lights, heating, a plug or a meter.
- **E. An open speaker.** If the Nest Audio should become one, the board does not exist yet: the two scaffold repositories need the enclosure measured and a layout drawn. Working designs exist only for the Nest Mini and Home Mini, and the official reference is the Voice Preview Edition. Trigger: wanting a local voice satellite.
- **F. One probe before any voice work.** Whether llama-server answers the Ollama API that Home Assistant's Ollama integration expects, which would make the local model usable without Ollama. Trigger: only with idea D.

## 7. Not checked

- Whether the speaker stays castable with the internet blocked for good.
- A local interface for the microphones: none was found, and the search was not exhaustive.
- A kernel or bootloader source for the Nest Audio outside the two manifests the search agent decoded.
- The SoC and teardown details, which rest on search snippets.
- Whether the device at .15 is the Nest Audio; its model name was not read.
- Whether mDNS discovery of Cast devices works on this LAN today.
- Whether llama-server speaks the Ollama API.
- GitHub code search was not run; the web search agent saw forums through search snippets, and the two Home Assistant community threads were not read.
- No live LAN scan was run; the live evidence is the ARP cache plus three connections to one device.

## 8. Sources

- Home Assistant home page: https://www.home-assistant.io/
- Installation: https://www.home-assistant.io/installation/
- Authentication providers: https://www.home-assistant.io/docs/authentication/providers/
- OpenAI integration: https://www.home-assistant.io/integrations/openai_conversation/
- Read by the search agents: https://www.home-assistant.io/integrations/ollama/, https://www.home-assistant.io/blog/2025/05/22/deprecating-core-and-supervised-installation-methods-and-32-bit-systems, https://hacs.xyz/
- Google's published Nest source: https://nest-open-source.googlesource.com/manifests/+/refs/heads/main/README.md (opened here) and the `nest_audio` manifests below it (decoded by the search agent)
- Nest speaker research, read by the search agent: https://www.securityweek.com/researcher-says-google-paid-100k-bug-bounty-smart-speaker-vulnerabilities/, https://downrightnifty.me/blog/2022/12/26/hacking-google-home.html, https://hackaday.com/2022/06/20/breaking-google-nest-hubs-secure-boot/, https://support.google.com/googlehome/answer/7029485, https://www.howtogeek.com/do-smart-speakers-work-without-an-internet-connection/, https://community.home-assistant.io/t/tts-and-media-stopped-working-on-nest-audio-speaker-works-fine-on-other-google-cast-devices/768425, https://community.home-assistant.io/t/nest-audio-drop-in-pcb-open-source-replacement-following-the-minis-success/984377, https://www.ifixit.com/Teardown/Google+Nest+Audio+Teardown/146986, https://www.techinsights.com/products/ddt-2010-813, https://www.home-assistant.io/blog/2024/12/19/voice-preview-edition-the-era-of-open-voice/
- GitHub: each named repository, metadata and README through the GitHub REST API on 2026-12-10. The Nest Hub exploit write-up linked from `frederic/chipicopwn`: https://fredericb.info/2022/06/breaking-secure-boot-on-google-nest-hub-2nd-gen-to-run-ubuntu.html
- In this repository: `docs/reviews/2026-10-29_19-40_router-configuration-review.md`, `docs/archive/AUDIO_CASTING_HISTORY.md`, `platforms/nixos/hardware/bluetooth.nix`, `docs/services/hermes.md`, `docs/research/2026-10-02_paperless-ngx-ai-internet-sweep.md`, `AGENTS.md`.

## Addendum (2026-12-14): the speaker itself, read live

Read while answering the owner's question whether Home Assistant should take the Nest Audio as well. Labels as above. Repository state `cd74e5976`.

- **The device at .15 is the Nest Audio** [live]: `GET /setup/eureka_info?param=version,name,timezone,uptime` over HTTPS on port 8443 answers `name: NestAudio6203`, `cast_build_revision: 3.78.540761`, `release_track: stable-channel`, `timezone: Europe/Berlin` and an uptime of 70198 s at the read; TCP 8009 accepts a connection. The `device_info` parameter returns no such object on this build, so the model name is still not read as a field; the device name is the evidence. The call goes through `openssl s_client -quiet -connect 192.168.1.15:8443`.
- **mDNS discovery of Cast devices works on this LAN** [live]: 8 s after `Starting Home Assistant...` (04:27:20 on 2026-12-14) the unit's journal carries two `Error occurred loading flow for integration cast: No module named 'pychromecast'` lines (04:27:28) and no `cast` line in the 5352 lines captured to 19:04. A flow is created only when a discovery source matched, so zeroconf met at least one Cast device. Which devices matched is not logged; the LAN also holds TVs with Cast or AirPlay (the desktop's Bluetooth list names two Samsung TVs and an LG webOS TV), so the speaker is not the only candidate.
- **Media and TTS to a Nest Audio over Cast are not blocked by Google** [live, the community thread of section 8, read this time]: its first poster had played media and TTS through a Nest Audio for a long time before 2024-09. The failures in the thread trace to the speaker not resolving the media URL (Cast devices use 8.8.8.8 and 8.8.4.4 whatever the DHCP DNS says, so the URL must name an IP address or a publicly resolvable host; the Home Assistant Cast page says the same) and to a race between start-up and the first play. That is the catch of idea B's Cast route in this fleet: Home Assistant listens on loopback only and `hass.<domain>` is a LAN name, so the URL of a TTS clip is not reachable from the speaker as the instance stands.
- **The Google route** [live, the Home Assistant pages]: the Google Assistant SDK integration broadcasts to Google Assistant speakers without interrupting playback, sends text commands and plays the answer on a media player. It needs a Google Cloud OAuth app (in Testing the credentials expire every 7 days), Home Assistant in the speakers' own network, and its commands show up in My Google Activity. The Google Home integration is the other direction, Google Assistant controlling Home Assistant, and wants Home Assistant reachable from the internet with a certificate, or Home Assistant Link.
- **The Cast integration is one `extraComponents` entry on this build** [live, the 2026-12-07 nixpkgs copy named under "Sources and how each fact was checked"]: `python3Packages.pychromecast` is 14.1.1, the pin this note names, and `cast` is in the nixpkgs component list.
- **The speaker is not paired with evo-x2 over Bluetooth** [live]: `bluetoothctl devices Paired` lists two devices named `AF98-1` and no Google or Nest device, so idea B's Bluetooth route needs a pairing first.

Linked from `ROADMAP.md`, Theme 8.
