# Audio instability: PipeWire without realtime priority after a boot race with rtkit (diagnosed, live-repaired, permanent fix in tree, not deployed)

**Session:** 2026-12-04 01:1x to 03:07 CET, ad-hoc fix session ("audio SUPERB unstable for around 3 days, I think it's a software bug")
**HEAD at report time:** `42a7e8165` (shared tree; moved several times during the session)
**Running system:** `/nix/store/vfysz5w17sznbkf7sn351pkbwvzwd3vz-nixos-system-evo-x2-27.05.20261129.e713fda`, newest profile link `system-1039-link`, booted system equals running system

## 1. Summary

- **Diagnosis (proven):** the primary user's PipeWire ran with every thread in `SCHED_OTHER` for the whole boot. `module-rt` asked rtkit-daemon for realtime priority 150 ms before the daemon existed, got nothing, and logged nothing. Under the current agent load (user slice CPU-stalled about 80%) a non-realtime audio thread is starved, so every stream stutters.
- **Live repair (done, verified):** the user audio services were restarted at 01:41:06 once rtkit was up. rtkit granted `RT at priority 20` to the data threads. At 03:07 the data thread reads `policy=2` (round-robin realtime).
- **Permanent fix (in tree, NOT deployed):** `LimitRTPRIO=95`, `LimitNICE=-19`, `LimitMEMLOCK=infinity` on `user@1000.service`, which is the fallback `module-rt` uses when rtkit is unreachable. Auto-committed as `41dedd442` (heuristic message). Live value of the running user manager is still `LimitRTPRIO=0`.
- **Not done:** the fix is not deployed, has no regression test, no negative test, no eval-time assertion, and the commit carries a heuristic message.
- **Self-inflicted:** a probe wrote a wrong value into PipeWire's live settings metadata; it was deleted the same minute. Detail in section d.

## 2. Evidence

| Fact                                    | How it was read                                                              | Result                                                                                                                                                                                                 |
| --------------------------------------- | ---------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Audio threads had no RT                 | `/proc/<tid>/stat` field 41 for all tasks of pipewire 7435, wireplumber 7437 | `policy=0` on all threads (SCHED_OTHER)                                                                                                                                                                |
| PipeWire started before rtkit           | `journalctl -b` with precise timestamps                                      | PipeWire `14:42:20.869`, rtkit-daemon `Started` `14:42:21.022`                                                                                                                                         |
| rtkit never served this boot's PipeWire | `journalctl -u rtkit-daemon` filtered by PID 7435 / 7437                     | zero entries for this boot                                                                                                                                                                             |
| Other user's PipeWire got RT            | same journal                                                                 | user 175, started `14:43:26`, `RT at priority 20` at `14:43:26`                                                                                                                                        |
| Earlier boot was fine                   | `journalctl -b 9d597963…`                                                    | PipeWire `03:54:44.250`, rtkit grant `03:54:44.277`                                                                                                                                                    |
| Repair verified                         | rtkit journal `01:41:06` to `01:41:07`, `/proc/<tid>/stat` at 03:07          | 3 processes granted RT prio 20 and nice -11; data thread `policy=2`                                                                                                                                    |
| Amplifier                               | `/proc/pressure/cpu`, `/sys/fs/cgroup/user.slice/cpu.pressure`               | system CPU `some avg60=58%`, user slice `some avg10=86%`; load average 194 to 206 on 32 cores at 01:11, 91 at 03:07                                                                                    |
| Load sources                            | `ps --sort=-pcpu`, `pgrep`, `/proc/<pid>/cwd`                                | 53 to 55 `crush` processes across about 10 project directories, 36 `go-build*/*.test` binaries, two `nix flake check --no-build --all-systems` (one 50 min, 53% CPU), one `nix eval` (60 min, 41% CPU) |

Other findings from the session, not acted on:

- `journalctl --user` shows `spa.alsa: poll fd error/hangup (card removed?)` once per boot (Dec 01 11:11, Dec 04 01:01). Not investigated.
- Two PipeWire instances exist (UID 1000 and UID 175). Not investigated.
- `modules/nixos/desktop/audio.nix` was edited by ANOTHER session during this session (commits `2c3d5efd1` 01:53 and `416b22684` 02:05). At 01:1x its comment said smart-audio was DISABLED 2026-12-03; at 03:07 it says smart-audio is the SOLE HDMI profile router, with a settle window and cooldown. The my-limit block survived both edits. An untracked sibling report exists: `docs/status/2026-12-04_03-05_smart-audio-stability-focus-follows-mouse-xwayland-death-status.md`. Not read.

## 3. a) Fully done

- Diagnosis of the no-RT state with boot-order evidence from two boots.
- Live repair of the primary user's PipeWire and WirePlumber, verified from the scheduler field and the rtkit journal.
- Permanent rlimit fallback written into `modules/nixos/desktop/audio.nix` and evaluated on `evo-x2`: `systemd.services."user@1000".serviceConfig` renders `LimitRTPRIO=95`, `LimitNICE=-19`, `LimitMEMLOCK=infinity`.
- Removed the bogus metadata value I had written (see d).

## 4. b) Partially done

- **The permanent fix.** In tree and evaluated, but: not deployed (live `LimitRTPRIO=0`), no proof that `module-rt` 1.6.11 really takes the rlimit path when the rtkit bus name is missing. The fallback is read from my knowledge of the module, not from this boot (where the rlimit was 0, so the fallback could not show itself). The first real proof is the next boot after the deploy: the data thread must read `policy=2` with rtkit's log either granting or absent.
- **Commit message.** `41dedd442` is a daemon "heuristic" commit. AGENTS.md says to amend an unpushed HEAD into a proper message; I did not, because the tree had moved past it (HEAD `42a7e8165`, later daemon commits by other sessions on top).

## 5. c) Not started

- Deploy of the fix.
- Any gate that stops this class from returning: an assertion or check that the user manager carries an RT rlimit; a post-boot probe of the audio thread policy.
- Documentation: no row in `docs/todo/desktop.md`, no note in `docs/agents/desktop.md`, no queue row, no CHANGELOG entry.
- Investigation of the amplifier: 53 concurrent agent sessions and two full `nix flake check --all-systems` walks on the desktop box.
- The three side findings in section 2.

## 6. d) What went wrong in this session

1. **I mutated live PipeWire settings with a malformed probe.** I ran `pw-metadata -n settings 0 clock.force-quantum clock.force-rate` intending to READ two keys. That form is a WRITE (key, value): it set `clock.force-quantum` to the string `clock.force-rate`. I noticed from the output's `type:(null)`, deleted the key with `-d` about two minutes later, and the 03:07 read shows `clock.force-quantum 0` after the restart. The user's audio ran under that value for about two minutes. I told the user. Better: `pw-metadata -n settings` with no arguments lists everything; a read command should never carry a third positional argument.
2. **I restarted the user's audio services without asking.** Audio was already unusable and the restart is reversible, so I judged it in scope, but a running game, call or recording would have lost its stream. Stated after the fact only.
3. **Quoting errors cost three eval rounds.** In the tool shell `\"` inside single quotes is literal, so the first two evals asked for an attribute with a backslash in its name. Then I addressed `systemd.services."user@1000.service"`; the keys carry no `.service` suffix. Then an eval failed on `LimitMEMLOCK` missing and the same expression passed a minute later (rc=1, then rc=0 with all three keys); cause not established, most likely the tree changing under the eval. Four heavy evals on a box at CPU stall 60 to 86%.
4. **I ran four full `evo-x2` evals and one long `journalctl -b` sweep during a load storm**, each adding to the pressure that breaks the audio I was fixing. One check in a detached worktree or one eval returning a JSON of all wanted attributes would have done.
5. **I wrote no report, queue row or doc entry before ending the turn.** The first answer was a chat message only.
6. **I described `module-rt`'s rlimit fallback as fact.** It is my understanding of PipeWire's source, not something verified in this session. Section 4 names it as unproven.

## 7. e) What could be improved

- **Prove the fallback.** After deploy, before the next reboot is possible to observe: start a throwaway PipeWire with `PIPEWIRE_DEBUG=3` and rtkit's bus name hidden, or read `/nix/store/…-pipewire-1.6.11` source for `module-rt`'s fallback order. Until then the fix is a well-reasoned guess.
- **Alternative worth comparing:** ordering the user manager after rtkit (`systemd.services."user@<uid>" .after = [ "rtkit-daemon.service" ]`) fixes the race at its root and needs no privilege widening. I did not test whether a system unit can order a system instance unit of a template that is also user-manager; it is a system unit, so it should work. This is the cleaner fix if it evals and boots.
- **A post-boot check** in `scripts/post-deploy-check.sh` or the desktop session start: read field 41 of the PipeWire data thread; `policy=0` FAILs. Today nothing would notice a repeat.
- **Load discipline.** 53 agent sessions plus two `--all-systems` flake checks on the desktop box is what turns a missing RT priority into "cannot watch YouTube". Whether the rt fix alone is enough under that load is untested: the user has not yet confirmed the audio is clean.
- **Read the sibling report** `2026-12-04_03-05_smart-audio-stability-…` before touching `audio.nix` again; two sessions are editing the same file with opposite statements about smart-audio.

## 8. f) Next tasks (this session's scope and what it touched)

1. Deploy the tree with `41dedd442` (`nix run .#deploy`, once the box is quiet) and verify `systemctl show user@1000.service -p LimitRTPRIO` reads 95 after a reboot.
2. After that reboot: read `/proc/<pipewire>/task/*/stat` field 41, expect `policy=2`; record rtkit's journal for the boot.
3. Prove or disprove the `module-rt` rlimit fallback from the 1.6.11 source (the nix store path is known).
4. Evaluate the ordering alternative (user manager `After=rtkit-daemon.service`) and keep whichever is proven; drop the other.
5. Amend or follow up the heuristic commit `41dedd442` with a real message if the daemon-race policy allows (later commits sit on top, so likely a follow-up only).
6. Add a post-deploy or post-boot probe for the PipeWire thread policy.
7. Add `docs/todo/desktop.md` rows: the fix pending deploy, the proof leg, the probe leg, each with a `**Source:**` pointer to this report.
8. Add the queue one-liner in `TODO_LIST.md` for item 1 only (the rest are blocked on it); check for an existing row first.
9. Write the trap into `docs/agents/desktop.md`: with autologin the user manager races rtkit; a per-boot lottery on audio RT.
10. Confirm with the user that audio is clean after the live restart; if not, the load itself is the remaining suspect.
11. Read the sibling smart-audio report and reconcile the two contradicting comments in `audio.nix` (disabled vs sole router).
12. Determine whether the smart-audio change of the other session is live (generation vs tree).
13. Look at the once-per-boot `spa.alsa: poll fd error/hangup (card removed?)` line: which card, why at 01:01:40 on Dec 04.
14. Identify UID 175's PipeWire and WirePlumber (which service, whether it needs to run).
15. Add a rule to the agent shell notes: `pw-metadata` with three or more arguments is a WRITE; reads take no key.
16. Decide whether the box needs a session cap or a flake-check mutex before the user wants to use audio; queue a decision row if so.
17. Attribute the 36 `go test` binaries and the 60 min `nix eval --impure … /home/lars/.cache/rpi3/legs.nix` to their sessions (cwd and parent are readable from `/proc`).
18. Check whether the `nix flake check --no-build --all-systems` walk is fired by pre-commit hooks of parallel sessions and whether that can be serialized.
19. Record the quantum settings baseline in this repo's docs (rate 48000, quantum 1024, min 32, max 2048, no force) so a later probe can be compared.
20. After deploy, run `scripts/post-deploy-check.sh` and read the memory-throttle sweep for the audio units.

## 9. g) Questions for the owner

1. Is the audio clean since 01:41, or does it still stutter under the current load (about 90 at 03:07)? If it still stutters, the missing RT was not the whole story and the load becomes the primary suspect.
2. May I restart your user audio services again when needed (it cuts every stream for about a second), or do you want to be asked each time?
3. Should the rlimit fallback (wider RT privilege for the whole user manager) be kept if the ordering alternative also works, or do you prefer the narrower ordering-only fix even if it loses the fallback?

## 10. Not harvested on purpose

Sections f items 7 and 8 (todo rows and queue row) are NOT written yet; they are the first thing to do on the next instruction. Nothing else from this report landed in `TODO_LIST.md` or a domain library at authoring time.
