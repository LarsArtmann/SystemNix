# Home Assistant announcements on the Nest Audio: the speech server proven under its real sandbox and its CPU quota raised on a measurement; a scratch instance shows every entity the design predicted and creates the Cast entry by itself; the spoken end to end, the deploy and the live proof are still open; the session stopped for instructions

**Session:** this instance, 2026-12-14 about 22:50 to 2026-12-15 07:36 CET, evo-x2, after one compaction and two interruptions. The request was "Set it up: leveradge subagents": make the Google Nest Audio a media player of Home Assistant and give the instance a working local text-to-speech announcement path, then prove it on the live instance. This report continues the report of 02:50 and covers 02:50 to 07:36.

**Scope line.** Describes `d858e7ec7` (`git rev-parse --short HEAD`, 2026-12-15 07:36). Every edit of this session is committed, all of it by the auto-commit daemon (the last of mine in `74aa5bd3a`, 02:45, the network edge and the corrected comments, and the CPU quota in a commit of about 03:15). At 07:36 the working tree carried edits of other sessions that I did not touch: `CHANGELOG.md`, `docs/status/README.md`, `docs/todo/pipeline.md`, `scripts/broadwell-verify.sh`, `tests/broadwell-deploy-scenarios.sh`, and three untracked status reports of 07:27. Another session edits `modules/nixos/services/home-assistant.nix` beside me (the display telemetry template: `f69072c0f`, 05:55:57, 8 insertions and 1 deletion in the display part of the file); nothing of theirs and nothing of mine overlapped.

**Verified here (read from the host and from builds between 02:50 and 07:36, each by a fresh command):**

| What                                               | How                                                                                                                                                                                                                           | Reading                                                                                                                                                                                                                       |
| -------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| The speech server under its unit's sandbox         | its unit rendered by the evaluation, written as a transient unit file under `/run/systemd/system` (39 keys: `DynamicUser`, `PrivateUsers`, seccomp, `ProtectSystem`, loopback-only network, `MemoryMax` 1G), started 04:35:59 | `Ready` at 04:36:00 on `127.0.0.1:18119`; ten syntheses of a 3.5 s sentence answered; memory peak 279 MB at two cores, 283 MB with no quota, 358 MB at eight cores; `memory.events` all zero                                  |
| Its CPU quota                                      | the same unit three times, the same sentence, load 133 to 157                                                                                                                                                                 | `CPUQuota` 200% (the default of `harden`): 17.2 s, 12.3 s, 14.4 s wall. 800%: 6.3 s (cold), 3.35 s, 3.49 s, 3.17 s. No quota: 6.4 s (cold), 3.3 s, 2.7 s. The unit now carries 800%                                           |
| Its idle cost                                      | the unit's journal at its runtime limit                                                                                                                                                                                       | 657 ms of CPU and at most 93.6 MB of memory over one hour idle                                                                                                                                                                |
| The voice directory                                | the derivation the unit's command line names, realised (`nix-store --realise`)                                                                                                                                                | two files, the model fetched at build time (108.9 MB in 3 s, hash-checked), `rc` 0                                                                                                                                            |
| A scratch Home Assistant with the new dependencies | the package of the tree, the configuration file the host really writes (from a detached worktree at `4c398290f`, ports 18117 and 18120), onboarding through the API                                                           | started without recovery mode; onboarding `users` 200, token 200, `core_config` 200, `analytics` 200; its entities: `media_player.nestaudio6203` ("NestAudio6203"), `tts.piper`, `script.announce`, `input_text.announcement` |
| The Wyoming entry                                  | `POST /api/config/config_entries/flow` (`wyoming`, then `host` and `port`)                                                                                                                                                    | `create_entry`, title `piper`, state `loaded` on the first run                                                                                                                                                                |
| The Cast entry                                     | the same API (`cast`)                                                                                                                                                                                                         | `abort`, `single_instance_allowed`: an entry "Google Cast", state `loaded`, was already there. Home Assistant creates it by itself through its mDNS discovery. No step by hand                                                |
| The speaker's state                                | `pychromecast` 14.1.1 from the unit's Python path, a status read                                                                                                                                                              | volume level 0.3718, not muted, no app running (the tone of 23:11 left nothing behind)                                                                                                                                        |
| The access token of a scratch instance             | a service call 35 minutes after onboarding                                                                                                                                                                                    | 401 on every call: a token from `/auth/token` lives 30 minutes and my first onboarding did not keep the refresh token                                                                                                         |
| Rehearsal residue                                  | `systemctl show`, `ss -ltnH`, `ls /run/systemd/system`                                                                                                                                                                        | all three rehearsal units stopped at 07:36, the transient unit file removed, `LoadState` not-found, no listener on 18117, 18119 or 18120                                                                                      |
| Load and pressure                                  | `/proc/loadavg`, `/proc/pressure/io` at 07:36                                                                                                                                                                                 | load 151, 186, 164; io `some` 48 % (avg10), 56 % (avg60)                                                                                                                                                                      |

**Not verified, and why:**

- No sentence has reached the speaker through Home Assistant. The one attempt answered 401 everywhere (the expired token); after the re-onboarding the Wyoming entry sat in `setup_retry` because the speech server's rehearsal unit had reached its one-hour runtime limit at 05:35:59, and I did not get to a second attempt before this report.
- Why the Wyoming entry was in `setup_retry` is inferred from that limit (the entry was re-read at about 05:40, four minutes after the limit) and not read from the entry's own error.
- The whole-host evaluation with the feature enabled, the negative tests, the deploy, the two live checks of Gatus, the screenshot: not started.
- The rendered YAML, the Caddyfile and the config gate were last built at about 02:05. The module changed afterwards in the speech server's unit only (quota, network edge), which none of the three reads, but the gate has not been rebuilt on the current commit.
- The live Home Assistant was read at 03:04 (active since 01:59:08) and its journal again at 07:36 for one error text; its state in between was not read.

## What changed since the report of 02:50

1. **A wrong claim is out of the module.** `--local-files-only` was removed: it belongs to the server's other backend and stops no download under Piper's. The speech server's unit now has a loopback-only network edge (`IPAddressAllow = "localhost"`, `IPAddressDeny = "any"`) with an assertion that reads the rendered unit, so a later override that opens it fails the evaluation.
2. **The CPU quota of the speech server is eight cores** (`harden` gives two by default). The measurement stands in a comment at the unit.
3. **The rehearsal tool takes the shape of a unit file**, not `systemd-run -p`: on systemd 262 the flags `CPUQuota=200%`, `DevicePolicy=closed` and an empty `CapabilityBoundingSet=` each end with `Unknown assignment`.
4. The report of 02:50 is corrected in place at three places (it named the HEAD of its minute, `107f476c2`, where the commit of the last edit, `74aa5bd3a`, was meant).
5. The evaluations moved to a detached worktree, `~/.cache/hass-nest-audio/wt` (at `4c398290f`), because the shared tree did not parse at 04:54: another session's in-flight edit joined a comment and the next line in `modules/nixos/services/display-telemetry.nix:16` (`# ... feature._: {`), and every evaluation of the tree failed until it did.

## a) Fully done

1. The speaker probe, the package build, Piper without a sandbox, the three voices with their hashes, the module with its ports, Caddy site, assertions, script, dashboard view, unit and two Gatus checks (all committed, switched off): as in the report of 02:50.
2. The speech server under its unit's real sandbox: starts, speaks, stays inside its memory bound.
3. The CPU quota of the speech server, chosen on a measurement.
4. The network edge of the speech server with its assertion.
5. The scratch instance: the package, the real configuration file, onboarding, the Wyoming entry, the four entities with the ids the module derives.
6. The finding that the Cast entry needs no step by hand.
7. The scratch tooling under `~/.cache/hass-nest-audio/`: `rehearse.nix` (throwaway evaluation of a worktree), `diag.nix`, `make_piper_rehearsal.py`, `wyoming_tts.py`, `ha_api.py`, `ha_onboard.py` (keeps the refresh token now), `ha_refresh.py`, `ha_entries.py`, `ha_query.py`, `ha_announce.py`, `clip_proxy.py`, `cast_status.py`.

## b) Partially done

1. The end to end on the scratch instance: every piece was proven alone, the chain (script, speech, conversion, clip listener, speaker) was not run once.
2. The scratch tooling is written for the scratch instance only: `ha_announce.py` reads and restores a fixed volume and polls on after a 401.
3. The documentation: planned for seven files, none written. `docs/services/home-assistant.md` was edited by another session in the night.
4. The negative tests: planned as six legs, none written.

## c) Not started

1. `announcements.enable = true` on evo-x2.
2. The negative-test legs, among them the retargeting of `unloadable-flow` (it uses `cast` as an integration the package cannot load).
3. The whole-host evaluation and build on the committed revision.
4. The deploy and its anchors.
5. The Wyoming entry on the live instance (the only entry made by hand), the live announcement, its proof by Caddy's access log, journal and player state, the screenshot.
6. The documentation, the close-out of `docs/todo/services.md:1405` and `ROADMAP.md:127`, the review by a second reader, the harvest into `TODO_LIST.md`.
7. Removal of the detached worktree at the end (`git worktree remove`).

## d) Totally messed up

Nothing on the host is damaged. The live instance was not touched. What went wrong in these five hours:

1. **A failed rehearsal unit sat in the system's failed set for two hours.** The speech server's unit had a one-hour runtime limit; at 05:35:59 systemd stopped it with `Result=timeout` and left it `failed` until I removed it at 07:36. The live health checker counts a failed unit, so the owner may have had a toast for `ha-speech-rehearsal.service`. A rehearsal unit needs its removal in the same step as its start.
2. **The one attempt at the spoken end to end ran on an expired token** and my script printed forty lines of `401` instead of stopping. The first onboarding script also assumed the shape of `/api/onboarding` (a list on 2026.12) and kept no refresh token.
3. **My rehearsal file rendered the configuration itself** and kept three `null` keys that upstream filters out, so the scratch instance went into recovery mode over a file the host never writes. I read the cause from the live file before touching anything; the fix was to render upstream's file.
4. **I cited a wrong commit in the first report** (`107f476c2` for `74aa5bd3a`): I read HEAD and assumed it carried my last edit. `git log -- <file>` was the command I needed.
5. **Guessed APIs four times in a row** (pychromecast: an `await`, a signature, `wait_for`) before reading `dir()`; three failed `systemd-run -p` starts before the unit file; one regex that matched `site-packages` in every entry. Each cost a round trip of a minute or more.
6. **The second message of the owner's first request is still unanswered** ("also can and", cut off).
7. **Five hours for four proofs.** Every evaluation takes one to three minutes on this box (load 130 to 190, io `some` up to 92 %), and I spent several on diagnostics that one read of the source would have replaced.
8. The earlier mistakes stand as written in the report of 02:50 (the `--local-files-only` claim from a report, the rehearsal without its inputs, the noise, the test tone at 23:11).

## Noticed on the way, not mine, not touched

- **The live Home Assistant logs a template error of the display sensors**: `TemplateRuntimeError: No test named 'startswith' found` occurs four times in its journal since the 01:59 start. The same error appeared in my scratch instance. Another session is editing exactly that template (`f69072c0f` at 05:55 and uncommitted display files at 04:54); whether a fix is deployed I did not verify.
- The shared tree did not parse at 04:54 (`display-telemetry.nix:16`), which fails every evaluation of every session until it parses again.
- A freshly onboarded instance gets two entries "Google Translate text-to-speech" in `setup_error` from the onboarding's default integrations. The live instance has none; a rebuilt instance would, and they name a cloud service.

## What did I forget? What could have been done better? What could still be improved?

**Forgotten or late:**

- That a token from the onboarding expires: the runbook's rows on onboarding say how to get one and not how long it lives.
- That a rehearsal unit with a runtime limit ends as a failed unit.
- That Home Assistant orders nothing between itself and the speech server: after a reboot the Wyoming entry retries until the server is up. Harmless (it retries), but an `After` and `Wants` on the Home Assistant unit would make the first announcement after a boot immediate.
- That the negative-test leg `unloadable-flow` breaks the moment the feature is enabled (known since 23:20, still open).
- The scratch instance answers `single_instance_allowed` for a second entry of a domain: the script that creates entries must read the list first.

**Better next time:**

- Run the chain end to end first with the cheapest possible instance, then polish. I proved the pieces one by one for hours and have not heard one sentence.
- Read the library's signatures and the HTTP shapes from the installed source before writing a client; print short, stop on the first failure.
- Put every rehearsal unit's removal in the same command as its start, with a deadman.
- Cite a commit from `git log -- <file>`, never from HEAD.

**Still improvable in the design:**

- `ha_announce.py` should stop at the first 401, and restore the volume it read rather than a number typed in.
- The script `announce` cannot pass a volume. A quiet test needs `volume_set` before and after; a `volume_level` on the script would be one call.

## e) What we should improve

1. Nothing calls `script.announce` yet (no webhook, no automation, no tie to the incident pipeline). That is the next design step and it was not requested.
2. The voice dropdown of `tts.piper` lists every voice of Piper's catalog; a voice that is not in the store fails at the request. The script pins its voice; the UI does not.
3. Gatus only opens a TCP connection to the speech server. A timed silent synthesis with a textfile metric would see a server that listens and cannot speak.
4. `wyoming-piper` costs 4.12 GiB in the store for a speech server that idles at 94 MB.
5. The two entries: the Cast one comes by itself, the Wyoming one is one command by hand after every rebuild of the instance. A small idempotent script (read the entries, create what is missing) would make it a single step; it belongs in `scripts/` only with its own tests.
6. Start order between `home-assistant` and the speech server (`After`, `Wants`).
7. The clip listener is plain HTTP on the LAN address, by necessity; a second consumer of `internal_url` would need its own path on it.
8. A general tool that renders any unit of the evaluated configuration as a transient unit file for a rehearsal (the seed exists in `make_piper_rehearsal.py`).
9. The "Energy cost" dashboard title against its third tab.
10. The latency of a whole announcement (speech, conversion, the speaker's fetch) is unmeasured; the synthesis alone is 3.2 to 6.3 s under the current load and 0.6 to 1.2 s on a quiet box.
11. `harden`'s two-core default on inference units: the measurement of this unit is worth a sentence where `harden` is defined.

## f) Up to 50 things to get done next

In flight, in order (this session's remaining steps):

1. Run the chain once on the scratch instance: start the speech unit (no runtime limit, or a longer one), refresh the token, wait for `tts.piper` to leave `unavailable`, then `ha_announce.py` with the clip stand-in; the proof is the speaker's `GET /api/tts_proxy/<token>.mp3` in the stand-in's log.
2. Remove the scratch units in the same command as the test ends.
3. `ha_announce.py`: stop at a 401, restore the volume it read.
4. `After` and `Wants` from the Home Assistant unit to the speech server.
5. `announcements.enable = true` on evo-x2 in `configuration.nix`.
6. Negative legs: retarget `unloadable-flow` to `apple_tv`; add Cast or Wyoming dropped, `internal_url` not the clip address, Caddy off, the speech server's network edge opened, an `https://` clip address against the mint-SAN assertion, a typo in `script.announce` as a build leg; run `CASES=homeassistant,homeassistant-control bash scripts/negative-test-lints.sh` from the worktree.
7. Whole-host evaluation and build at the committed revision in the detached worktree: toplevel with `--keep-going`, the registry matrix (regenerate on drift), the config gate, `nix flake check --no-build --all-systems`.
8. Deploy from a clean tree, in the foreground, from the agent shell; verify profile generation, boot entry, both units, Caddy's listener on 8120, the two Gatus checks after their first intervals.
9. On the live instance: read the entries, wait for the Cast entry to appear by itself, create the Wyoming entry (`127.0.0.1`, 8119) if missing.
10. One live announcement at a low volume; prove it by `access-http:__192.168.1.150:8120.log` (a 200 from `192.168.1.15`), the journal, the player's state; screenshot the "Speaker" view with headless Helium.
11. Documentation: the module's header facts (from the measurements of both reports), the runbook (units, how to use, measured, monitoring, traps: token lifetime, transient units, `systemd-run -p`, the entry by hand, verify by hand, rollback), `docs/agents/DOMAIN_LANGUAGE.md`, `FEATURES.md`, `CHANGELOG.md`.
12. Close `docs/todo/services.md:1405` and update `ROADMAP.md:127`.
13. A read-only review subagent on the diff; fix what it finds.
14. `git worktree remove ~/.cache/hass-nest-audio/wt`; trash the scratch token files; leave `~/.cache/hass-nest-audio/` as the evidence.
15. Harvest into `TODO_LIST.md` whatever is left when this session stops.

Candidates after that (roadmap and todo fuel, not commitments):

16. An inbound door for announcements: a token-gated webhook or an automation trigger that calls `script.announce`, rate limited.
17. Speak the P0 alerts that today only toast on the speaker.
18. A timed silent synthesis that writes `wyoming_piper_synthesis_ok` to a textfile collector, with a Gatus rule on it.
19. Restrict the TTS entity's voice list to the voices in the store, or ship a second voice beside the first.
20. Measure the latency of a whole announcement and the speaker's behaviour while it plays music (interrupt, resume, volume); decide whether an announcement restores what played before.
21. A volume policy for announcements (a fixed level, restore afterwards).
22. Decide on upstream's empty `StateDirectory` of the speech server.
23. Rename the dashboard title now that it holds metering, displays and the speaker.
24. Look for a Wyoming speech server without the training stack, or an override without its extras.
25. An idempotent `scripts/` tool for the Wyoming entry, with a fixture.
26. A post-deploy leg for the announcements in `scripts/post-deploy-check.sh` (both listeners, a 404 on the clip path).
27. The two "Google Translate text-to-speech" entries of a fresh onboarding: keep, or remove them in the onboarding of a rebuilt instance.
28. Reconcile the research addendum with the measurements (the Cast URL facts and the automatic entry are confirmed; the "Google's resolvers" statement is still taken from a community thread).
29. A second Cast device policy: decide whether the Cast entry should carry an allow-list with the speaker alone once another Cast device is on the LAN.
30. `docs/agents/integration-registry.md`: write down the pattern "a loopback support daemon that belongs to another service's entry".
31. `docs/agents/systemd.md`: the three keys `systemd-run -p` refuses, and the unit-file form of a rehearsal.
32. A sentence at `harden` about inference units and the two-core default, with this measurement.
33. Archive the reports of this session once the work is done.

## g) Questions I can not answer myself

1. **Which voice and language should announce by default?** I chose British English (`en_GB-cori-high`), because the speaker's own locale is en-GB and the instance is English; a German voice (`de_DE-thorsten-high`) and an American one (`en_US-ryan-high`) are one line away.
2. **May the tests speak on the speaker?** The proof needs one sentence on the scratch instance and one on the live one. I would play both at volume 0.08 and put the speaker's level (0.3718) back; say when, and whether normal volume is wanted instead.
3. **Your second message arrived cut off ("also can and").** What was it going to ask? I do not know whether it named a second feature, and I do not want to guess.

**Harvest note.** Section f, items 1 to 15, are this session's own next steps and are deliberately not harvested into `TODO_LIST.md`: they are in flight, and a queue row for them would duplicate work. Items 16 to 33 are candidates that need a ruling first (which door, which voice, which devices) and are not harvested either. If this session stops before item 15, the items left become queue rows at that moment.

**Evidence** (under `~/.cache/hass-nest-audio/`, outside the tree): `rehearse.nix`, `diag.nix`, `ha-shape.json`, `piper-unit.json`, `make_piper_rehearsal.py`, `ha-speech-rehearsal.service` (the removed transient unit's copy), the ten `piper-*.wav` with their logs, `ha-scratch/` (the scratch instance's directory: its `.storage` holds no credential any more that I know of, its tokens are `scratch-token` and `scratch-token.refresh`, both mode 0600, still to trash), `clip-proxy.log`, `cast-status.out`, `wt/` (the detached worktree at `4c398290f`).

> **Appendix (2026-12-16 03:05, not a rewrite):** continued by [the report of 20:45](./2026-12-15_20-45_home-assistant-announcements-live-nest-audio-speaks-through-local-speech-server-deployed-as-1058-from-pre-wave-commit-forced-gates-first-live-announcement-19h38-status-self-review.md) and [the report of 03:02](./2026-12-16_03-02_speaker-announcements-live-in-generation-1061-close-out-open-no-screenshot-no-queue-rows-two-subagents-died-on-usage-limit-cleanup-stopped-two-owner-units-status-self-review.md). Since this snapshot: the chain ran on the scratch instance (13:41:54, the speaker fetched its clip), the feature is deployed and live, the first live announcement was at 19:38:29. Open from here: the screenshot; the cut-off second message of the owner.
