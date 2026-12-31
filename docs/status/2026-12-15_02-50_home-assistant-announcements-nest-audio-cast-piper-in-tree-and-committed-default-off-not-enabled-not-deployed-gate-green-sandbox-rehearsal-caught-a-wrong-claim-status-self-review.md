# Home Assistant announcements on the Nest Audio: Google Cast and local speech are in tree and committed, switched off; the config gate is green with them on; nothing is enabled, deployed or proven end to end; one sandbox rehearsal caught a wrong claim of mine

**Session:** this instance, 2026-12-14 about 22:50 to 2026-12-15 02:50 CET, evo-x2, after one interruption and one compaction. The request was "Set it up: leveradge subagents": make the Google Nest Audio a media player of Home Assistant and give the instance a working local text-to-speech announcement path, then prove it on the live instance.

**Scope line.** Describes `107f476c2` (`git rev-parse --short HEAD`, 2026-12-15 02:50). The auto-commit daemon committed every edit of this session between 00:13 and 02:45 (`453860fa6`, `787ec5917`, `dcaff4cff`, `1916cda5b`, `0e4613a4f`, `767f3f49d`, `74aa5bd3a`; corrected 03:06, the list named the HEAD of that minute instead of the commit that carries the last edit); nothing of mine is uncommitted. At 02:50 the working tree carried edits of other sessions that I did not touch: `CHANGELOG.md`, `TODO_LIST.md`, `docs/status/README.md`, `docs/todo/pipeline.md`, a staged new file `platforms/nixos/broadwell/lid.nix`, and two untracked status reports of 02:47 and 02:49.

**Verified here (read from the host and from builds between 23:00 and 02:50, each by a fresh command):**

| What                                        | How                                                                                                                                      | Reading                                                                                                                                                                                                                                                                                   |
| ------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| The speaker takes a clip from a LAN address | `castnow` at 23:11, an HTTP server of mine on `192.168.1.150:18120`                                                                      | the speaker (`192.168.1.15`, Nest Audio, `NestAudio6203`) fetched `/tone.wav` with 200; a 2 s quiet tone played                                                                                                                                                                           |
| The packages build                          | ad-hoc `nix build` of Home Assistant with `cast` and `wyoming`, and of `wyoming-piper`                                                   | rc 0 in 14 s, everything from cache.nixos.org; Home Assistant's closure stays 1.51 GiB, `wyoming-piper`'s is 4.12 GiB (4,421,088,480 bytes)                                                                                                                                               |
| Piper speaks                                | `wyoming-piper` 2.5.4 unsandboxed, a Wyoming client of mine, 4 runs                                                                      | a 2.3 to 2.4 s wav (22050 Hz, mono, 16 bit) in 0.58 to 1.18 s wall; it names its service `piper`                                                                                                                                                                                          |
| The config gate with the feature on         | throwaway evaluation of evo-x2 with `announcements.enable = true` (`~/.cache/hass-nest-audio/rehearse.nix`), `nix build ... configCheck` | rc 0 (1 min 6 s): 11 components, 5 config flows, `failures` 0, `log_warnings` 0, 9 under `version_skew`                                                                                                                                                                                   |
| The Caddy site renders                      | same evaluation, `services.caddy.configFile` (formatted and validated by Caddy in its derivation)                                        | rc 0; the site `http://192.168.1.150:8120` carries `@clip path /api/tts_proxy/*`, `reverse_proxy localhost:8117`, `respond 404`, and its own access log                                                                                                                                   |
| The rendered YAML                           | same evaluation, `configuration.yaml`                                                                                                    | `internal_url: http://192.168.1.150:8120`, `input_text.announcement`, `script.announce` (`tts.speak` on `tts.piper`, player `media_player.nestaudio6203`)                                                                                                                                 |
| The speech server's unit                    | same evaluation, `nix eval ... piperShape`                                                                                               | `MemoryMax` 1G, `MemoryHigh` 858993459, `Restart` always, `IPAddressAllow` localhost, `IPAddressDeny` any, 39 keys in all                                                                                                                                                                 |
| Live state                                  | `systemctl show home-assistant.service`, `ss -ltnH`, the REST API with the off-repo token                                                | unit active since 01:59:08, `NRestarts` 0; no listener on 8119 or 8120; entries `analytics`, `backup`, `bluetooth`, `marketplace`, `shelly`, `sun`; no `media_player`, `tts`, `script` or `input_text` entity; the journal of the 01:59 start still says `No module named 'pychromecast'` |
| Generation                                  | `/nix/var/nix/profiles`, `systemctl show caddy.service`                                                                                  | `system-1055-link`, from another session's deploy (log of 00:28:22); Caddy active since 2026-12-13 00:10:26, not restarted by it                                                                                                                                                          |
| Rehearsal residue                           | `ls /run/systemd/system/ha-speech-rehearsal.service`, `systemctl show`                                                                   | removed at 02:45 (trash), `LoadState` not-found                                                                                                                                                                                                                                           |

**Not verified, and why:**

- The speech server has not run under its unit's sandbox: the one attempt failed (section d) and the second attempt was not started before this report.
- No Home Assistant instance has loaded the Cast or the Wyoming integration, and no synthesized clip has reached the speaker. The scratch-instance rehearsal is written but not run.
- The whole-host evaluation with the feature enabled on evo-x2 has not been run: the feature is off in `platforms/nixos/system/configuration.nix`.
- No negative-test leg exists for the four new assertions, and one existing leg (`unloadable-flow`) is known to break once the feature is enabled.
- The live deploy, the two config entries, the end-to-end announcement, the screenshot, the documentation and the review are not started.
- Not measured: the speech server's memory under its sandbox, the latency of a full announcement, what the speaker does when it is already playing, and what other Cast devices the LAN holds.

## What was built (all committed, all switched off)

- `lib/ports.nix:412` `wyoming-piper = 8119` and `:419` `home-assistant-media = 8120`; both free on the host and unused in the tree before.
- `modules/nixos/services/caddy.nix`: the mint-SAN assertion reads one list now (`mintSanForeignHosts`, `:58`) and leaves out sites whose address says `http://`, because Caddy serves those without a certificate; and the clip listener (`:1200`), rendered only while `services.home-assistant.announcements.enable` is on: it proxies `/api/tts_proxy/*` to Home Assistant and answers 404 to everything else.
- `modules/nixos/services/home-assistant.nix` (1685 lines): the option group `announcements` (`:1353`: `enable`, `speaker`, `voice` as an enum of three voices whose models are fetched at build time under their hash, and the internal `clipAddress`); `piperVoices` (`:173`) and the voice directory `piperVoice`; `homeassistant.internal_url` becomes the clip address while the feature is on (`:515`); `input_text.announcement` and `script.announce` (`:642`); a "Speaker" view of the dashboard (`:840`); `cast` and `wyoming` in `extraComponents` (`:1494`); the speech server on the upstream NixOS module with the fleet's restart policy, memory bound, failure toast and a loopback-only network edge (`:1543`, `:1560`); four assertions; two Gatus checks ("Home Assistant Speech" over TCP, "Home Assistant Speaker Path" over HTTP, `:1654`, `:1665`).

Facts this session established by reading the deployed source (Home Assistant 2026.12.1, `wyoming-piper` 2.5.4):

- Home Assistant builds the address of a synthesized clip from `homeassistant.internal_url` (`helpers/network.py`, `get_url`, without a request context) and serves it without a token at `/api/tts_proxy/<token>.<format>`. A plain `http://<ip>:<port>` is an accepted `internal_url`.
- The sign-in component (`auth_oidc` 1.4.0, `tools/helpers.py:17`) builds every address from the request's origin, never from `internal_url`: the change cannot reach the Pocket ID sign-in.
- Home Assistant 2026.12.1 has no `config_entries:` key for YAML any more: the Cast and Wyoming entries must be created through the config-flow API after the deploy, and again on a rebuilt instance.
- The Cast flow is one form (`known_hosts`, may be empty) and one entry for every Cast device on the LAN; the Wyoming flow asks for `host` and `port`. The Wyoming entity is `tts.piper`; the Cast entity is `media_player.` plus the device's name in lower case.
- The ffmpeg binary is an absolute store path in this package (`components/ffmpeg/__init__.py:40`), so the wav-to-mp3 conversion of the TTS manager needs nothing on the unit's `PATH`.
- `wyoming-piper` reads `<voice>.onnx` and `<voice>.onnx.json` flat from a data directory, takes `--data-dir` more than once and searches them in order. It advertises every voice of its catalog as installed although one is on disk (read from its `info` event).
- `--local-files-only` does not do what its name says under the Piper backend: with a voice file missing it downloads the file into its first data directory (section d). It only sets an offline flag for the server's other backend.

## a) Fully done

1. The speaker probe: the Nest Audio fetches a plain-HTTP clip from an IP address on the LAN.
2. The packaging proof: Home Assistant with `cast` and `wyoming`, and `wyoming-piper`, build from the locked nixpkgs.
3. The local speech proof without a sandbox: Piper synthesizes from voice files that lie flat in one directory.
4. The three voices with their hashes (`en_GB-cori-high`, `en_US-ryan-high`, `de_DE-thorsten-high`; the files are in the store).
5. The module, the Caddy site and the two ports, committed and inert.
6. The build-time proof with the feature on in a throwaway evaluation: config gate green, Caddyfile green, YAML and dashboard rendered as intended.
7. The research addendum in `docs/research/2026-12-10_home-assistant-fit-nest-audio-open-software-review.md` (committed earlier by the daemon).
8. The scratch tooling under `~/.cache/hass-nest-audio/`: `rehearse.nix` (the throwaway evaluation), `make_piper_rehearsal.py` (renders the unit as a transient unit file), `wyoming_tts.py` (a Wyoming client), `ha_api.py` (REST with the token read from its file), `ha_onboard.py` (onboards a scratch instance), `clip_proxy.py` (a stand-in for the Caddy clip listener).

## b) Partially done

1. The speech server's sandbox rehearsal: written, failed once for two reasons (section d), fixed in the module, not repeated.
2. The end-to-end rehearsal with a scratch instance and the real speaker: scripts written, not run.
3. The negative tests: planned as six legs (five new, one retargeted), none written.
4. The documentation: planned for seven files (module header facts, runbook, `docs/agents/DOMAIN_LANGUAGE.md`, `FEATURES.md`, `docs/todo/services.md:1405`, `ROADMAP.md:127`, `CHANGELOG.md`), none written.
5. Monitoring: the two Gatus checks are declared, never evaluated on the whole host (the gatus coverage audit and the integration registry's check rules have not seen them).

## c) Not started

1. `announcements.enable = true` on evo-x2 (`platforms/nixos/system/configuration.nix:1415`).
2. The whole-host evaluation and build at the committed revision (toplevel with `--keep-going`, the registry matrix, `nix flake check --no-build --all-systems`).
3. The deploy, with its anchors (profile generation, boot entry).
4. The Cast entry and the Wyoming entry on the live instance, through the config-flow API.
5. The proof: `script.announce` on the live instance, the speaker's fetch in Caddy's access log `access-http:__192.168.1.150:8120.log`, the journal, the player's state, a screenshot of the "Speaker" view.
6. The review of the diff by a second reader, and the close-out of `docs/todo/services.md:1405` and `ROADMAP.md:127`.
7. The harvest of this report's section f into `TODO_LIST.md` (see the note there).

## d) Totally messed up

Nothing on the host is damaged and nothing live was changed by this session. What went wrong in the session itself:

1. **A claim from a report went into the module unmeasured.** I wrote that the speech server "downloads nothing under `--local-files-only`" and passed the flag, on the word of a subagent's reading of the source. The sandbox rehearsal disproved it at 02:27:38: with the voice's directory not built, Piper tried to download into the read-only store path and the unit ended with `OSError: [Errno 30] Read-only file system`. Corrected in `74aa5bd3a` (02:45:41; corrected 03:06, the first version of this line named `107f476c2`, the HEAD of that minute): the flag is gone, the comments say what the server does, and the unit's network edge (`IPAddressAllow = "localhost"`, `IPAddressDeny = "any"`, with a self-pinning assertion) makes "the store is the only source" true. The wrong comment sat in HEAD from `787ec5917` (00:13) to `74aa5bd3a` (02:45), inert because the feature is off.
2. **The rehearsal itself was run wrong twice.** It dropped upstream's first data directory (so the store became the download directory), and the voice directory had never been built: my throwaway build realised the gate and the rendered files, not the unit's input. A rehearsal must build what its command line names before it starts it.
3. **`systemd-run -p` refuses three of this unit's keys on systemd 262**: `CPUQuota=200%`, `DevicePolicy=closed` and an empty `CapabilityBoundingSet=` each end with `Unknown assignment`. I found them one failed start at a time (three starts). A transient unit file under `/run/systemd/system` takes every key; `make_piper_rehearsal.py` writes that now.
4. **Noise.** A client ran three times against a port nothing listened on and printed three full tracebacks; one command listed about 250 voices of Piper's catalog. Both cost context and nothing else.
5. **The daemon committed intermediate states of mine** (seven commits between 00:13 and 02:45, among them the wrong comment of item 1). Each state evaluated and was inert, which is what I planned for; the wrong claim was not planned for.
6. **A failed transient unit sat in `/run/systemd/system` from 02:27 to 02:45**, in state `failed`, where the live health checker counts a failed unit. Removed at 02:45.
7. **A test tone played on the owner's speaker at 23:11** (2 s, quiet), announced only afterwards. The speaker's Default Media Receiver may still be left idle on it.
8. The interruption at about 23:47 cut the session in the middle of the piper unit's design; the work resumed from the summary with one lost report-reading cycle.

## What did I forget? What could have been done better? What could still be improved?

**Forgotten or late:**

- The existing negative-test leg `unloadable-flow` uses `cast` as its example of an integration the package cannot load. With `cast` in `extraComponents` that leg becomes a no-op and fails. I saw it at 23:20 and have not retargeted it yet.
- The registry matrix (`nix build .#registry-matrix`) and the gatus coverage audit will see two new checks and two new ports. Not run.
- The Gatus HTTP check of the clip path probes `/api/tts_proxy/healthcheck.wav` and expects 404. Whether Home Assistant answers 404 there without logging a failed login (its ban middleware logs anonymous 401s) is not measured; the path is token-free by source, so it should be 404.
- The dashboard is still titled "Energy cost" and now gets a "Speaker" view. I left the title because the sidebar name is the owner's way in; it reads oddly now.
- Upstream's `StateDirectory = wyoming/piper` stays on the speech server although the voice is in the store; the directory would be created and stay empty.

**Better next time:**

- Measure a behavioural claim on the real binary before it becomes a comment; the rehearsal that caught it should have come before the tree was touched, as the plan said.
- Build every input a rehearsal command names, then start it; and check a listener before running a client against it.
- Give subagents the question "what does flag X do" only together with "quote the lines that decide it", and read those lines myself before writing them down.
- Keep outputs small: count first, print few lines.
- Write the module's header facts from a measurements file kept during the session, not from memory at the end.

## e) What we should improve

1. The announcements exist only as an action (`script.announce`). Nothing calls it yet: no webhook, no automation, no tie to the incident pipeline (a Discord alert that is also spoken). That is the next design step, and it was not requested.
2. The voice dropdown of the TTS entity will list every voice of Piper's catalog, and a voice that is not in the store fails at the request. The script pins its voice; the UI does not. A per-entity restriction is worth a row.
3. Gatus can only open a TCP connection to the speech server. A real synthesis on a timer, writing a textfile metric, would see a server that listens and cannot speak.
4. `wyoming-piper` 2.5.4 costs 4.12 GiB in the store because its Piper backend drags a training stack (torch and friends) into the closure. `/nix` has 322 GiB free, so it fits, but a slimmer build or a lighter Wyoming TTS server is worth a look.
5. The two entries (Cast, Wyoming) are made by hand after every rebuild of the instance. A small idempotent script would make that one command; it belongs in `scripts/` only with its own tests.
6. The clip listener is plain HTTP on the LAN address, by necessity. Anything else built from `internal_url` now points at a listener that answers 404. On this instance that is nothing today; a second consumer (a camera, a webhook URL shown in the UI) would need its own path on that listener.
7. A transient-unit rehearsal of a unit's sandbox needs a tool: `systemd-run -p` refuses keys, and the unit-file form works. `make_piper_rehearsal.py` is the seed of a general one.
8. The "Energy cost" dashboard title against its third tab.
9. The first announcement latency (synthesis plus conversion plus the speaker's fetch) is unmeasured; the unsandboxed synthesis alone is about 0.6 to 1.2 s.

## f) Up to 50 things to get done next

In flight, in order (this session's remaining steps):

1. Build the voice directory (`nix-store --realise /nix/store/hxi598zrln1hgiqzkpxmghj3pf0ycjbb-piper-voice-en_GB-cori-high.drv` or `voiceDir` of `rehearse.nix`) and repeat the sandbox rehearsal of the speech server from the transient unit file; synthesize; read `MemoryPeak`; stop and remove the unit.
2. Scratch Home Assistant with the new package and the rendered YAML (ports 18117 and 18120): onboarding, Wyoming entry against the rehearsal's Piper, Cast entry, `clip_proxy.py` as the clip listener, `script.announce`, and the speaker's fetch in the proxy's log.
3. `announcements.enable = true` on evo-x2 in `configuration.nix`.
4. Retarget `unloadable-flow` to `apple_tv`; add legs for the five assertions (Cast or Wyoming dropped, `internal_url` not the clip address, Caddy off, the speech server's network edge opened, an `https://` clip address tripping the mint-SAN assertion) and one build leg (a typo in `script.announce`); run `CASES=homeassistant,homeassistant-control bash scripts/negative-test-lints.sh`.
5. Whole-host evaluation at the committed revision from a detached worktree: toplevel with `--keep-going`, the registry matrix, the config gate, `nix flake check --no-build --all-systems`.
6. Deploy from a clean tree, in the foreground; verify profile generation, boot entry, the two units, Caddy's listener on 8120, the two Gatus checks after their first intervals.
7. Create the Cast entry and the Wyoming entry on the live instance through the API; read which Cast devices the LAN holds.
8. Announce once on the live instance; prove it by the access log `access-http:__192.168.1.150:8120.log` (a `200` from `192.168.1.15`), the journal (no `Failed to cast media`), and the player's state; screenshot the "Speaker" view with headless Helium.
9. Documentation: the module's header facts (from measurements), the runbook (what it is, units, how to use, measured, monitoring, traps, verify by hand), `docs/agents/DOMAIN_LANGUAGE.md` ("one job" sentence), `FEATURES.md`, `AGENTS.md` where it describes the instance, `CHANGELOG.md`.
10. Close `docs/todo/services.md:1405` (the `pychromecast` half is decided: through `extraComponents`) and update `ROADMAP.md:127` (the Nest Audio is adopted for announcements).
11. A read-only review subagent on the diff; fix what it finds.
12. Update `TODO_LIST.md` from whatever is left of items 1 to 11 when this session stops.

Candidates after that (roadmap and todo fuel, not commitments):

13. An inbound door for announcements: a token-gated webhook or an automation trigger that calls `script.announce`, with a rate limit.
14. Speak the P0 alerts that today only toast (the `notify-failure-p0@` path) on the speaker.
15. A timed silent synthesis that writes `wyoming_piper_synthesis_ok` to a textfile collector, with a Gatus rule on it.
16. Restrict the TTS entity's voice list to the voices in the store (or ship the German voice beside the English one).
17. Measure the full announcement latency and the speaker's behaviour while it is playing music (interrupt, resume, volume); decide whether an announcement should restore what played before.
18. A volume policy for announcements (fixed level, restore afterwards).
19. Decide on the empty `StateDirectory` of the speech server (drop it with `mkForce`, or keep upstream's).
20. Rename the dashboard title now that it holds metering, displays and the speaker.
21. Look for a Wyoming TTS server without the training stack, or an override of `piper-tts` without its extras.
22. A repo tool that renders any unit of the evaluated configuration as a transient unit file for a rehearsal.
23. The registry's Service Matrix and the integration manifest after the two new checks (regenerate, compare).
24. A post-deploy leg for the announcements in `scripts/post-deploy-check.sh` (the two listeners and a 404 on the clip path).
25. A VM or eval test for the mint-SAN exemption (an `http://` site needs no SAN, an `https://` IP site still trips), if the negative leg of item 4 is not enough.
26. Reconcile the research addendum with what was measured tonight (the Cast URL facts are confirmed; the "Google's resolvers" statement is still taken from a community thread).
27. A second Cast device policy: the TV on the LAN will appear as a media player too; decide whether the Cast entry should carry an allow-list with the speaker alone.
28. `docs/agents/integration-registry.md`: the pattern "a loopback support daemon that belongs to another service's entry" (the speech server is watched under Home Assistant's entry) written down where the registry rules live.
29. The `docs/status/` reports of this session archived once the work is done.
30. The speaker's idle Default Media Receiver after the test tone: a `quit_app` once the live entry exists.

## g) Questions I can not answer myself

1. **Which voice and language should announce by default?** I chose British English (`en_GB-cori-high`) because the speaker's own locale is en-GB and everything on the instance is English; a German (`de_DE-thorsten-high`) and an American voice (`en_US-ryan-high`) are one line away. Which one do you want to hear?
2. **May a live test speak on the speaker tonight?** It is 02:50. The proof of the feature needs one or two spoken sentences on the real speaker; I can hold them until you say the time is right.
3. **Your second message arrived cut off ("also can and").** What was it going to ask? I do not know whether it was a second feature (for example Bluetooth, the Google Assistant, or the TV as a second speaker) and do not want to guess.

**Harvest note.** Section f, items 1 to 12, are this session's own next steps and are deliberately not harvested into `TODO_LIST.md`: they are being executed now, and a queue row for them would duplicate work in flight. Items 13 to 30 are candidates, not commitments; they are not harvested either, because each one needs a ruling first (which door, which voice, whether the TV counts). If this session stops before item 12, items 1 to 12 become queue rows at that moment.

**Evidence** (under `~/.cache/hass-nest-audio/`, outside the tree): `rehearse.nix`, `rehearse-build.out` and `.err` (the green gate build), `gate-log.txt` (the gate's report), `piper-unit.json`, `make_piper_rehearsal.py`, `piper-rehearsal.sh`, `ha-speech-rehearsal.service` (the copy of the removed transient unit), `wyoming_tts.py`, `wyoming_info2.py`, `ha_api.py`, `ha_onboard.py`, `clip_proxy.py`, `voice-paths.txt`, `voices/` (the three voices' files, `SHA256SUMS`), `ha-journal.log`, `eureka.json`.

> **Appendix (2026-12-15 07:40, not a rewrite):** continued by [the report of 07:35](./2026-12-15_07-35_home-assistant-announcements-nest-audio-speech-server-proven-under-sandbox-quota-raised-on-measurement-scratch-instance-shows-every-entity-cast-entry-creates-itself-spoken-end-to-end-deploy-live-proof-open-status-self-review.md). Moved since this snapshot: the speech server has run under its unit's sandbox (section "Not verified", first bullet, and b.1), its CPU quota is eight cores, and a scratch instance has shown the four entities. Still as written here: nothing enabled, deployed or spoken on the live instance.
