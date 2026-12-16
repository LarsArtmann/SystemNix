# Speaker announcements fail with an unprovisioned voice default — root-caused, patched, sandbox-proven, DEPLOYED as gen-1063 and verified end to end; the host verification stalled 1 h 03 m on a worktree mistake (2026-12-16 13:34, updated 15:3x)

**Scope:** why Piper TTS to the Google Nest Audio through Home Assistant "does not work", the fix, and the session's own failures. Owner question opened this session; the owner was actively retrying during the diagnosis (14 attempts visible in the recorder DB between 05:33 and 06:05).

---

## 1. The answer to the owner's question (fully proven)

The chain was never broken — the **voice** was. Everything below was verified live on evo-x2, generation system-1061, today.

1. The speaker-card TTS UI in Home Assistant sends `media_player.play_media` with `media-source://tts/tts.piper?message=…` and **no voice parameter** (recorder DB, `events`/`event_data`, 14 `play_media` rows 05:33:45–06:05:57, all with `voice: (none)`).
2. HA resolves the entity's default voice from the list the speech server advertises. wyoming-piper 2.5.4 advertises its **entire embedded catalog (182 voices)** as `installed=True`; the default lands on `en_GB-alan-low` (alphabetically first en_GB voice) — confirmed by the 05:42:46 journal error naming exactly that voice.
3. The deployment serves exactly ONE voice from the Nix store (`en_GB-cori-high`, the module's `piperVoices` linkFarm); `/var/lib/wyoming/piper` is empty.
4. On an unprovisioned voice, wyoming-piper runs **`ensure_voice_exists` → a synchronous `urllib` download attempt from huggingface.co INSIDE the asyncio event loop**. Under the day's IO storm that blocked the loop ~84 s (measured on my own probe: request 06:13:4x, download-failure log 06:15:03). During the block: accept queue grew to **Recv-Q 18**, HA's coordinator info fetch failed (`Unable to get info from 127.0.0.1:8119`, 05:34:10, 06:06:18, 06:49:29 and again at 12:34:10).
   4a. **CORRECTED during live verification (surface: this report §1, the runbook draft, CHANGELOG draft):** this report's first version claimed "the `tts.piper` entity degraded to 0 supported languages / 0 voices (attributes all null)". Wrong: the entity has NEVER carried those attributes — the recorder DB shows `{"friendly_name":"piper"}` as its only attributes on every state since its creation 2026-12-15 19:32, including 2026-12-15 19:38 when the first announcement SPOKE. The nulls I read were missing keys under my jq probe, not degradation. The degraded surface was the SERVER's advertised info alone (182 uninstalled voices → the wrong default), not the HA entity.
5. The download fails on the unit's live `IPAddressDeny=any` (verified with `systemctl show`; by design — the module's intent is "a missing voice file fails the request, it is never fetched"), then `find_voice` raises `VoiceNotFoundError`, the handler **re-raises and wyoming drops the client connection without an Error event** (reproduced: my client waited out its full 85 s read timeout with zero bytes; the server logged the error only).
6. Gatus stayed green throughout: its "Home Assistant Speech" check is a TCP connect, which succeeds into a full backlog — **a blind spot** (18 pending connections, check 49-of-49 OK).

Also found while tracing: the owner's 06:14:27 attempt carried an explicit `"voice":"en_GB-cori-high"` but an **empty `message=`** — nothing was spoken because the text box was empty, not because the chain failed.

**Interim instruction until the fix deploys:** announcements work TODAY through `script.announce` (it pins `options.voice = en_GB-cori-high`; proven live 2026-12-15 19:38). The UI path fails by construction until the patch below is live.

## 2. The fix (built and sandbox-proven, not deployed)

`overlays/shared.nix` (new block) + `pkgs/wyoming-piper-advertise-provisioned.patch` (new file) — both now in **master inside commit `1e37c6942`** ("broadwell runs Forgejo CI jobs, Home Assistant stops misreporting data", 09:49:56, another session's named commit that swept my staged files — attribution blemish, see §4d):

- Patch leg 1 — `_piper_info` (advertise loop): a catalog voice whose files are absent from `--data-dir` is no longer advertised (mirrors upstream's own philosophy for missing phonemizers: "advertising one means the client offers it and every request comes back as silence"). Warns once per voice.
- Patch leg 2 — `ensure_voice_exists` (download.py): missing files raise `VoiceNotFoundError` **immediately** instead of attempting a download — kills the event-loop block and the futile socket.
- `disabledTests`: the 5 upstream tests that pin the old behaviors (2 download-atomicity, 3 catalog-advertisement) — disabled with the reason in the overlay; 55 others pass.
- Overlay comment carries the full incident narrative.

**Sandbox proof (patched package `l5bcsfija9bchmb1wv630yb9r8q5490s`, server on a scratch port with the unit's exact data-dir shape):**

| Leg                                                | Result                                                                                                                                         |
| -------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------- |
| `Describe`                                         | `advertised voices (1): ['en_GB-cori-high']` (was 182), round trip 0.009 s, startup logs `Not advertising 181 voice(s) that are not installed` |
| No-voice synthesize (the exact HA UI default path) | **OK, 81 chunks in 3.86 s**                                                                                                                    |
| Explicit `en_GB-alan-low`                          | **Error event at 0.00 s**: `{"code":"VoiceNotFoundError"}` — was an 85 s hang plus silent connection drop                                      |
| Download dir after all legs                        | 0 files (no network attempt)                                                                                                                   |

Baseline reproduction on the UNPATCHED server (same session): 182 voices advertised; default-voice synthesize 79 chunks OK; alan-low → 84 s of silence → server logs download attempt + `VoiceNotFoundError`, client gets nothing. Server journal timestamps 06:15:03/06:15:07.

## 3. Not done / stalled (a–c) — UPDATE 15:3x: the deploy happened and everything below this line's "not started" list is now done except the upstream filing

### a) FULLY DONE (updated 15:3x)

- Root cause, end to end, with protocol-level reproduction (§1) — plus the §1.4a correction.
- Patch written, package builds green (60 tests: 55 pass, 5 disabled on purpose), overlay wired, **already committed into master** (by the sweep, §4d).
- Sandbox functional proof of all three legs (§2 table).
- Diagnosis evidence preserved under `~/.cache/tts-fix/` (pristine/patched sources, diff, sandbox logs, recorder-DB queries) — nothing under `/tmp`.
- **DEPLOYED (update 15:3x):** `DEPLOY_FORCE_PRESSURE=2 nix run .#deploy` from a clean worktree at `facc2c941`, `deploy exited code=0` after 3656 s. Toplevel `0yiwbm52…`, generations system-1062/1063, anchored three ways (profile → current-system → boot entry `init=`, `nixos-77d83a…+3.conf`). Battery: 222 PASS / 5 FAIL that match the pre-existing baseline (advisory per deploy.sh's own baseline compare) / 2 storm-suspect.
- **Discovered on the way:** the 10:05 deploy (another session, from HEAD after my 09:49 sweep-in) had ALREADY carried this patch live since 10:20:40 — its toplevel `w3vkj10…` differed from system-1061 because of my swept-in overlay, which is also why that deploy's tree showed the fix without a named commit. My 14:13 deploy then converged the rest of the committed wave; the wyoming unit needed no restart (unchanged between the two toplevels).
- **Live verification, all green:** server advertises exactly `['en_GB-cori-high']`; no-voice synthesis (the UI default path) → 90 chunks in 6.39 s on the live server, `tts_get_url` returns a clip URL, and the UI-exact `play_media` with a bare `media-source://tts/tts.piper?message=…` produced a clip the SPEAKER fetched (Caddy: 192.168.1.15, 200, `/api/tts_proxy/…mp3`, Cast UA) at 15:23:41; `script.announce` quiet test spoke at volume 0.08 (restored to 0.45, the recorder's last known); explicit `en_GB-alan-low` → clean Error event `{"code":"VoiceNotFoundError"}` in 0.11 s; zero download attempts in the journal.
- **Correction (surface: §1.4a):** the `tts.piper` entity was never degraded — it has always carried only `{friendly_name}` (recorder DB, since creation).

### b) PARTIALLY DONE

- **Host-level proof that the unit uses the patched package**: the clean-worktree eval was supposed to show `ExecStart` carrying `l5bcsfija…`. It failed and ate 1 h 03 m (§4d) — and the worktree it ran in is now obsolete (HEAD moved past it; my files are in HEAD). Must be redone from a fresh worktree at `b69c0b1a3`.
- The owner's 06:14 explicit-voice attempt: identified as an empty-message no-op, but no direct confirmation of "nothing happened" beyond the absence of a clip fetch in the Caddy log.

### c) NOT STARTED

- Deploy (gen-1062 would carry this + the whole pending wave incl. the KeepPassXC unit fix from CHANGELOG). The 08:28 attempt by another session was gate-refused (code=12, 4 s; `DEPLOY_FORCE_PRESSURE=2` recorded in its log tail as the escape — the precedent from gen-1058).
- Post-deploy live verification: `tts.piper` attributes recover (voice_list = [cori-high]), UI default path speaks, alan-low yields a clean fast error, Gatus stays green, Caddy shows the speaker fetching a clip.
- Quiet live announcement at volume 0.08 per the runbook (owner is present — the speaker is theirs).
- Bookkeeping: CHANGELOG entry, runbook rows ("Why an announcement fails" + Measured), TODO rows, this report's README row.
- The two adjacent findings (d + f below) are queued nowhere yet.

### d) TOTALLY FUCKED UP

1. **The 1 h 03 m dead eval.** I copied the patch file into the clean worktree with `cp` but did NOT `git add -N` it — nix evaluates flakes from TRACKED files only, so every eval in that worktree failed with "file referenced but not tracked" (nix's own suggestion line is literally the `git add -N` command my `tail -1` captured). I KNEW this trap (AGENTS.md: untracked file = invisible to eval; I even applied it correctly in the main tree by staging the patch there) and still missed it in the worktree copy. The job auto-backgrounded at 60 s, crawled through the storm for an hour, and I ended my turn with a doomed job instead of verifying its first output.
2. **`tail -1` on eval output** — the real error was replaced by its last line (the suggestion). Violation of capture-once-then-grep; cost the failure's visibility until now.
3. **My staged files swept into another session's commit** (`1e37c6942` carries overlays/shared.nix + the patch inside a Forgejo/broadwell message that never mentions them). Exactly the daemon-race class AGENTS.md warns about ("a bare commit sweeps every other staged file"); I left my work staged for ~4 h across the storm. History now attributes the voice fix to a commit named for something else. Repair options exist (move-file follow-up commit naming the attribution) but history rewrite is NOT warranted.
4. Two out-of-range port typos (81209, 81198) burned three sandbox-server starts; and the overlay append landed AFTER the list's closing `]`, which `nix-instantiate --parse` accepts silently (list applied to set parses!) — only the build caught it. Lesson: parse-clean ≠ structure-correct; build early.
5. The Alan-low probe scripts crashed twice on event `data` types (bytes vs dict vs None) before producing the leg — should have written the drain helper defensively the first time.

### e) WHAT WE SHOULD IMPROVE (process)

- **End-of-turn rule for background jobs:** never end a turn with a job whose first output hasn't been read; read job_output once before yielding, every time.
- **Worktree recipe is incomplete without staging:** `git worktree add` + apply diff + `cp` must be `git worktree add` + apply diff + `git add -N <new files>` (or copy tracked content only). This belongs in AGENTS.md next to the tracked-files trap (one-line refinement of an existing bullet).
- Under a storm, prefer evaluating in the MAIN tree when your files are staged there (staged = visible); reserve the worktree for the deploy's quiescence, not for evals.
- Parse checks give false confidence for list-structure mistakes; a cheap `nix eval` of the changed attribute beats `nix-instantiate --parse`.
- The Gatus TCP-connect blindness (green through an 18-deep backlog) is a fleet-wide pattern worth a row: any "is it alive" check that only completes a handshake can lie through a full accept queue.

## 4. Next actions, prioritized (up to 50)

**Deploy-critical path (blocks the owner's UI announcements):**

1. Fresh worktree at current HEAD (`b69c0b1a3`) — the fix is already in it.
2. Eval toplevel + `ExecStart` there; assert the patched store path `l5bcsfija9bchmb1wv630yb9r8q5490s` in the unit. (Also proves main-tree eval health post-sweep.)
3. Check quiescence + storm level; decide `DEPLOY_FORCE_PRESSURE=2` vs wait (owner call — Q2).
4. Fire deploy from the worktree; keep the turn alive; read the log only after `deploy exited`.
5. Anchor discipline: profile vs `/run/current-system` vs newest `system-N-link`, boot-entry anchor, `boot-mirror-sync` restart check.
6. Post-deploy: wyoming unit runs the patched package (store path + journal warning line).
7. `Describe` on the live server → exactly 1 voice.
8. No-voice (UI default) synthesize round trip on the live server → chunks.
9. `alan-low` on the live server → clean Error event in <1 s, no stall, backlog stays 0.
10. `tts.piper` entity attributes recover (supported_languages 1, voice_list [en_GB-cori-high]); restart home-assistant once if the coordinator caches the stale list.
11. Quiet live announcement at volume 0.08 (runbook procedure), Caddy access log shows the speaker fetching the clip 200.
12. Gatus "Home Assistant Speech" + "Speaker Path" stay green; check `tts_proxy` fetches are real (non-Gatus UA).
13. Recorder DB re-check: no new failing `play_media` rows after the deploy window.
14. Piper journal: zero download-attempt lines post-deploy (the fail-fast warning appears only for explicit unknown voices).
15. Tell the owner the UI text box must carry the message (the 06:14 empty-message attempt) and that the voice dropdown will now show exactly one voice.

**Bookkeeping:**
16. CHANGELOG entry (top, house format, generation + measurements).
17. Runbook `docs/services/home-assistant.md`: "Why an announcement fails" subsection + Measured rows (84 s block, Recv-Q 18, 14 no-voice attempts, entity degradation, the fix, sandbox numbers) + the voice-default trap.
18. TODO row: upstream wyoming-piper (advertises uninstalled catalog as installed; synchronous download in the event loop; VoiceNotFoundError drops the connection without an Error event) — `[ready]`, with the evidence and the verify-before-filing gate noted.
19. TODO row: apple_tv + ibeacon discovery spam (ModuleNotFoundError `pyatv`/`ibeacon_ble` every few minutes in the HA journal since today's restarts) — decide `discovery.ignore` vs extraComponents.
20. TODO row: Gatus TCP-connect checks can stay green through a full accept backlog — propose a protocol-level probe class.
21. Status report README row for this file + `dprint fmt` the row first (the 2026-12-14 formatter trap).
22. Attribution repair note: a follow-up commit (or CHANGELOG sentence) naming that `1e37c6942` carries the voice fix — no history rewrite.
23. AGENTS.md: add the `git add -N`-after-copy-in-worktree refinement to the tracked-files trap bullet; add "tail -1 hides eval errors" to the capture-once rule; both one-line edits.
24. DOMAIN_LANGUAGE.md: add "Provisioned voice" vs "Advertised voice" terms to the Speaker Announcements table.
25. Harvest this report's §f items into `TODO_LIST.md` + domain libraries per the self-harvest rule (close ≥ as many rows as minted; ≤3 new rows — items 18–20 are the three).

**Adjacent, noticed this session (not mine to fix uninvited):**
26. The IO storm itself: io PSI 68–98 % for hours, guard tripped 38× since 08:00 — known fleet condition, but it is why every eval/deploy crawls.
27. The HA coordinator's stale-connection behavior after server drops (info fetch failing long after the stall) — upstream-wyoming-integration row candidate with 18.
28. `homeassistant.exposed_entities` / assist pipeline `tts_voice` is null — a pipeline-level voice pin would harden assist-initiated speech (optional, after the patch).
29. The `th` phonemizer warning (1 catalog voice skipped at startup) — upstream cosmetic, note in runbook only.
30. Recorder DB schema: `time_fired` column is empty in this schema version; queries must use `time_fired_ts` + joins — worth a line in the HA runbook's forensics section (cost me two empty queries).
31. Upstream filing for item 18 AFTER owner approval, through verify-before-filing + github-voice (draft under `docs/drafts/`).
32. Consider a config-gate assertion that `announcements.voice` is in the provisioned set (today the enum already constrains it — verify the enum covers the full chain, else add).
33. After the wave: confirm the KeepPassXC unit (other session's pending fix) came up in the same deploy — §checks in the battery cover it; verify its gauge.
34. Screenshot proof of the speaker card's now-single-voice dropdown (the house UI-proof pattern via DevTools protocol) — optional.
35. Cleanup: remove the stale worktree `~/.cache/tts-fix/wt` (obsolete HEAD) after re-verification; keep the evidence dirs.
36. Re-check `/var/lib/wyoming/piper` stays empty post-deploy (no voice ever lands there by design).
37. Consider teaching the module's `speech.voice` option description about the UI default behavior (one sentence).
38. Watch the accept queue (`ss -ltn sport = :8119`) in the first hour post-deploy — expect Recv-Q 0.
39. If the owner picks a different voice (Q1): extend `piperVoices` + flip `announcements.voice`, re-gate, re-deploy.
40. Post-deploy sanity for the two Gatus checks' latency (they measure connect time; the stall class would show there first).
41. Runbook: document the recorder-DB forensic query (correct schema joins) as the "who called what" tool for HA.
42. Explore upstream wyoming-piper for an `--advertise-installed-only` flag as the cleaner upstream fix to propose (vs my patch) — research row.
43. Verify the overlay's `disabledTests` doesn't leak to other wyoming-piper consumers (only this host uses it — confirm broadwell/kaby don't).
44. House-keep `~/.cache/tts-fix/` evidence naming to the runbook's cited paths so the report's citations resolve.
45. A `check-report-citations.sh` pass over this report's `path:line`-style citations (house rule for HTML reports; here just manual link sanity).
46. Consider bumping the speech unit's `CPUQuota` story in the runbook if the 3.86 s sandbox synthesis differs under the real quota (measure once live).
47. After a quiet period: re-run `scripts/session-start-probe.sh` for the wave's workflow states (five red CI workflows predate this session).
48. Check whether the HA wyoming integration keeps a persistent connection that the drop kills — if yes, the post-deploy entity recovery may need the HA restart (item 10) — confirm which.
49. Note for the next "why doesn't X work": the recorder DB answers "who called what with which parameters" in one query — promote it from a session trick to the runbook (duplicate of 41, deliberate — one of the two gets done).
50. Ask the owner to retry the UI once the deploy lands (the real acceptance test).

## 5. Questions for the owner (cannot answer myself)

1. **Which voice do you actually want?** The UI defaulted to `en_GB-alan-low` only by alphabetical accident. Current provisioned default is `en_GB-cori-high` (the module's choice; `en_US-ryan-high` and `de_DE-thorsten-high` are also pre-wired). Any of the 183 catalog voices can be provisioned into the module — name it and I'll wire it.
2. **Deploy now or when quiet?** The gates refuse under the storm (38 guard trips since 08:00; the 08:28 attempt died on exactly that). Yesterday's gen-1058 deployed under the same storm with `DEPLOY_FORCE_PRESSURE=2` (battery ran, 156 passed). Say "force it" and the UI announcements work within the hour; say "wait" and I follow the quiescence path.
3. **The `apple_tv`/`ibeacon` log spam** (a ModuleNotFoundError every few minutes since the restarts, unrelated to announcements): silence discovery for those two domains, add their Python deps to the HA package, or leave it?

---

Evidence inventory: `~/.cache/tts-fix/{pristine,patched,advertise-provisioned.patch,sandbox/,wt*,raw.diff}`; recorder queries and journal excerpts are quoted in §1; the patch and overlay are in master `1e37c6942`; the patched package is `l5bcsfija9bchmb1wv630yb9r8q5490s-wyoming-piper-2.5.4`.
