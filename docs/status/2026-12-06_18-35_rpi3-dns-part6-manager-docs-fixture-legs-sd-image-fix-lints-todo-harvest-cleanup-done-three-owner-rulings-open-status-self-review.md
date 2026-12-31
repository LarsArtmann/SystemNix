# rpi3-dns part 6, manager session: docs, fixture legs, SD image fix, lints, TODO harvest, cleanup done; three owner rulings still open

**Scope:** this session only (2026-12-06, about 11:00 to 18:35). Manager role: nine Z.ai subagents with one item each, single commands run by me. Authoritative record of the previous part: `2026-12-06_07-50_rpi3-dns-deployed-desktop-stage1-live-t-tree-crush-guard-niri-renderer-fallback-pi-resets-gateway-ruling-open-status-self-review.md`. No deploy, no commit and no sops write happened in this session. The daemon swept every edit.

**Live state of the Pi is unchanged since the 07-50 report** (generation 4, dnsblockd active, keepalived BACKUP). Nothing was probed on the Pi in this session.

## a) Fully done

| #  | Item                                                                                                                                                                                                                                                                                                                          | Where                                                                                                                                                     | Proof                                                                                                                                                                                                                                                           |
| -- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1  | Runbook brought up to date: desktop section, greetd `multi-user.target` trap, `t`/`tree`, crush guard, Pi reset log, real deploy command, deploys 1 to 5, SD fix state                                                                                                                                                        | `docs/services/rpi3-dns.md` (275 to about 350 lines; sections "Pi resets without a known cause", "Deploy", "niri desktop", "expand-root-partition fails") | daemon commit `476587c7b`; `rg -n "build-host\|greetd\|Mod\+T\|reset\|crush"` hits; my follow-up edit on the SD paragraph                                                                                                                                       |
| 2  | `AGENTS.md`: host table row for `rpi3-dns`, routing row to the runbook, one bullet with three Pi deploy traps, one bullet with subagent prompt rules                                                                                                                                                                          | `AGENTS.md` lines 27, 72, 124, 193                                                                                                                        | daemon commit `48a11416c` (mixed with five foreign files)                                                                                                                                                                                                       |
| 3  | `FEATURES.md`: five stale "hardware not provisioned" lines replaced (lines 39, 48, 65, 542); `ROADMAP.md` line 34 replaced with the Pi next steps                                                                                                                                                                             | both files                                                                                                                                                | `git diff --stat` at edit time: 5 lines changed in FEATURES, 1 in ROADMAP                                                                                                                                                                                       |
| 4  | `CHANGELOG.md`: one entry for the bring-up, newest first                                                                                                                                                                                                                                                                      | `CHANGELOG.md` line 9                                                                                                                                     | daemon commit `d28c90f98`                                                                                                                                                                                                                                       |
| 5  | Two fixture legs for the Pi desktop: greetd `wantedBy` contains `multi-user.target`; `programs.niri.enable` and the home-manager foot option true; header item 12                                                                                                                                                             | `tests/test-dns-blocker-render.nix` lines 52 to 56, 721 to 736                                                                                            | eval of the exact leg expressions: `1 1 1`, rc=0, `~/.cache/rpi3/fixture-3.log`; daemon commits `94f6de287`, `616b1fd15`                                                                                                                                        |
| 6  | SD image `expand-root-partition` fix: root cause confirmed against upstream `nixos/modules/installer/sd-card/sd-image.nix:397` (util-linux 2.42 pads the `MAJ:MIN` column, journal shows `sfdisk: failed to parse partition number: '2  '`); override script with `tr -d '[:space:]'` and `set -e`, `ExecStart = lib.mkForce` | `platforms/nixos/rpi3/default.nix` lines 40 to 59 and 292 to 295                                                                                          | eval of `ExecStart` gives a store path; `printf '179:2  \n' \| gawk -F: '{print $2}' \| tr -d '[:space:]'` prints `2`; `bash -n` clean                                                                                                                          |
| 7  | Negative test group `sdimage`, two legs (`override-present`, `tr-dropped`), no toplevel eval                                                                                                                                                                                                                                  | `scripts/negative-test-lints.sh` (after the `llamachat` group)                                                                                            | `CASES=sdimage bash scripts/negative-test-lints.sh`: 2 passed, 0 failed, rc=0, `~/.cache/rpi3/negtest-sdimage.log`                                                                                                                                              |
| 8  | statix and deadnix on master                                                                                                                                                                                                                                                                                                  | `nix build .#checks.x86_64-linux.statix .#checks.x86_64-linux.deadnix --no-link`                                                                          | rc=0, `~/.cache/rpi3/lints-master.log`; the 8 remaining statix warnings are in files of other sessions (`selftests.nix`, `summit-planner.nix`, `dns-blocker.nix`, `test-kdump-capture-boot.nix`, `test-llama-vlm-accelerator.nix`), none in a file of this work |
| 9  | TODO harvest: 3 new queue rows (failover drill `TODO_LIST.md:485`, Pi reset forensics `:180` and `:181`, expand-root-partition `:180`), 2 owner-gated rows moved to the libraries, gateway `[decision]` row updated with the 2026-12-05 evidence                                                                              | `TODO_LIST.md`, `docs/todo/services.md`, `docs/todo/stability.md`                                                                                         | gate WARNs before 3, after 3 (`~/.cache/rpi3/todo-gate-{before,after}.log`); daemon commits `313b64b59`, `9abd65838`                                                                                                                                            |
| 10 | Annotations on two older reports, each under the title: 19-25 (4 stale claims: "not deployable yet", 16 secrets, 12 of 12 undervoltage samples, root not expanding) and 11-53 (3 stale claims: card in evo-x2's reader, first boot waits, display overlay "irrelevant")                                                       | the two `docs/status/2026-12-04_*` files, line 3                                                                                                          | daemon commit `ce51202bf`; `rg -c Annotation` 1 and 2                                                                                                                                                                                                           |
| 11 | Evidence README for the card backup                                                                                                                                                                                                                                                                                           | `~/.cache/systemnix-forensics/rpi3-card-2026-12-03/README.md`                                                                                             | 48 lines; `comm` of table names against `ls -A` clean                                                                                                                                                                                                           |
| 12 | Cleanup: worktrees `~/.cache/rpi3/wt` and `wt2` removed, `wt2-snap` (143 MB) trashed; BuildFlow's `dependabot.yml` edit (weekly gomod group for `pkgs/nix-import-lint`) ported to master; `bootstrap` GC root kept                                                                                                            | `.github/dependabot.yml`                                                                                                                                  | `git worktree list` no longer shows them                                                                                                                                                                                                                        |

## b) Partially done

1. **SD image fix.** In tree and negative-tested, NOT on the Pi and NOT proven on an ungrown card. The Pi's card is already grown by hand, so a deploy cannot show the fix working; only a fresh image plus a reboot can.
2. **`dns-blocker-render` check.** The two new legs are proven true by a standalone eval; the full check was not run in this session. It is red on master anyway on its ten gateway legs (item 2 of section g).
3. **Runbook.** Complete for what is known, but its statement that `desktop.nix` runs `niri-session` directly (not `dbus-run-session niri-session`) comes from the subagent's reading; my own grep for both strings in `desktop.nix` returned nothing, so the command line lives in another file and the wording is unverified by me.
4. **TODO harvest.** No row was ticked: rows 762, 691 and 3525 are not closed by the 07-50 report. The new drill row overlaps an older `.53` sanity row (question 3).
5. **Subagent prompt rules in `AGENTS.md`.** Written as a rule; `glm-5.4` is not named there as an allowed model.

## c) Not started

- `.53` failover drill (waits on the power answer).
- Closure-copy soak on the Pi (same).
- Journal forwarding from the Pi to evo-x2, or pstore (queued, `TODO_LIST.md:181`).
- Upstream nixpkgs filing of the sd-image bug (not made: it would post publicly under the owner's name; needs verify-before-filing and github-voice, and a search for an existing issue).
- Deploy of the SD fix and of everything since generation 4 to the Pi.
- DMS (desktop stage 2).
- Gatus and SigNoz for the Pi.
- Pi undervoltage and PSU diagnosis.
- Items 20 to 24 and 27 to 49 of the 07-50 list (zram re-measure, foot spawn, xwayland-satellite, dead gnome portal drop-in, resolv.conf `9.9.9.9`, blacklist unused kernel modules, and the rest).

## d) Totally fucked up (or close)

1. **A read-only subagent for a write task.** I dispatched the FEATURES and ROADMAP subagent without `access: write`; it could only report replacements, and I applied them by sed. Cost: one round trip, plus the risk of my line-number-based sed on a table file (verified afterwards by printing the five lines).
2. **A guessed assertion in a prompt.** My fixture prompt proposed checking `environment.systemPackages` for foot; foot is installed through home-manager and never enters that list, so the assertion would have been false. The subagent read the module and asserted the real option.
3. **Unverified claim passed on.** The runbook subagent "corrected" `dbus-run-session` out of the command line and I repeated that correction in my summary without checking it (see b3).
4. **Heavy nix under pressure.** I started statix and deadnix while io PSI avg10 was about 56 % (no other nix job was running at that moment). It passed; I did not check `SwapFree` and `MemAvailable` immediately before, only earlier in the session.
5. **Upstream filing skipped silently in the first summary.** I decided it was owner-gated and only reported it in the final table; the 07-50 list (items 16) had it as a plain task.
6. **A foreign worktree was nearly in scope.** `~/.cache/rpi3-ui/wt` (HEAD `b6a064f19`, files `labwc-man`, `mesa-src-path`, `copy-helium.log`) belongs to a parallel session working on the Pi desktop UI. I did not touch it. It means another session is working on the same compositor question that question 1 waits on.

Nothing broke: no deploy, no secret, no shared module changed in this session.

## e) What we should improve

1. Always pass `access: write` for editing subagents; check the dispatch call before sending.
2. Never put a guessed attribute path in a prompt; say "find where X is actually set and assert on that".
3. When a subagent corrects a fact I gave it, verify against the file before repeating it.
4. For an owner-gated item (filing, posting), say so in the first summary, not the last.
5. The box had two foreign nix jobs and io PSI near 60 % for most of the session; doc-only work first was right, but the lints should have waited for PSI below about 30.
6. The daemon bundled this session's edits with foreign files in `48a11416c`, `476587c7b` and others; attribution needs pathspecs, as AGENTS.md says.
7. `scripts/rpi3-deploy.sh` has still never run live; either retire it or run it once, it is now a second deploy path that only the runbook describes.
8. The Pi's own journal truncates, so every reset forensics task is blocked on the forwarding row; it should be the first technical task after power.

## f) Next tasks (ranked)

1. Owner looks at the Pi's monitor: picture? `Super+T` opens foot? (blocks 2 to 6)
2. Owner ruling: re-arm evo-x2's DNS gateway or keep it off (then rewrite the ten gateway legs; `dns-blocker-render` must go rc=0).
3. Owner names the Pi's PSU and cable; undervoltage check with `vcgencmd get_throttled`.
4. Build a fresh SD image with the `expand-root-partition` fix, flash to a spare card, boot, prove the root grows (the only proof of item a6).
5. File the sd-image bug upstream after checking for an existing issue.
6. `.53` failover drill: force VRRP to the Pi and back, dig parity from a LAN client.
7. Journal forwarding from the Pi to evo-x2 (or pstore), then the closure-copy soak with reset detection by boot id.
8. Deploy the current tree to the Pi (SD fix included) with the raw `nixos-rebuild` line; run `scripts/rpi3-deploy.sh` once to exercise its post-switch probe.
9. Coordinate with the `rpi3-ui` session: which compositor (niri software, sway, labwc, cage) is being built, and who deploys it.
10. Verify the `niri-session` command line in the runbook against the module.
11. Add `xwayland-satellite` or document "no X11 apps".
12. Remove the dead gnome portal drop-in and fix the Nautilus comment in `desktop.nix`.
13. Find why no `foot` process exists after login (test `Mod+T`).
14. Decide whether `Mod+Shift+E` with the 30 s backoff is the wanted logout on a single-user box.
15. Set a password for `lars` on the Pi, or document SSH-root-only.
16. Remove the `crush-update-providers` timer and crush package from the Pi, or document them.
17. Re-measure zram and `MemoryCurrent` of dnsblockd after a foot session; raise `memoryPercent` only if the 768M cap stays safe.
18. Blacklist unused kernel modules on the Pi (bluetooth, v4l2 codec) to save RAM.
19. Confirm the Pi's second nameserver `9.9.9.9` is intended.
20. Add the Pi to Gatus and SigNoz once power is fixed.
21. Add `rpi3-dns.home.lan` to the local zone or document the wildcard answer (row 775).
22. Decide on the two overlapping drill rows in `TODO_LIST.md` (`:485` and the older sanity row).
23. Run the full `dns-blocker-render` check after the ruling and record rc.
24. Re-verify evo-x2 sops parity against `parity-evo-x2.after.json` after the next evo-x2 deploy.
25. `AGENTS.md`: name `glm-5.4` as an allowed subagent model in the gemini bullet, if the owner agrees.
26. `docs/DOMAIN_LANGUAGE.md` DNS table: column widths misaligned by 2 to 3 characters (cosmetic).
27. Single-source the `t` alias for root and `lars`, or document the duplication.
28. Close the greetd note in the 21-18 report appendix.
29. Note `home-manager-lars.service` pulling `git` for lars only in the runbook.
30. Decide whether `lars` on the Pi gets fish.
31. Drop the `bootstrap` GC root once the owner confirms the Pi is stable.
32. Document that bootstrap generation 1 on the Pi still has the broken `expand-root-partition`.
33. Recompute the card image's sha256 in `~/.cache/systemnix-forensics/rpi3-card-2026-12-03/`.
34. The two `toplevel*-listing.txt` files in that evidence directory hold only "No such file" errors: recapture or mark as empty.
35. Inspect CI `Go deps audit` run 47516916218 (red, not caused by this work, not inspected).
36. Decide whether to keep `/home/lars/.cache/rpi3-ui/wt` (foreign session).
37. Add a `[blocked:user]` row for the PSU to `docs/todo/stability.md` if the harvest left it only in the runbook (the harvest subagent reported adding it; not verified by me).
38. Fix the 8 statix warnings in the foreign files named in a8, in their owning sessions.
39. Check the SD card health of the Pi (lifetime writes in sysfs if exposed).
40. Decide on pstore or ramoops availability for the Pi 3 (bcm2835 has no ramoops on most boards; verify before queueing).
41. Write the final status report for the whole rpi3-dns bring-up once items 1 to 8 are closed.
42. Record the `nix-import-lint` dependabot group in the BuildFlow docs, if BuildFlow owns `dependabot.yml`.
43. Run `scripts/session-start-probe.sh` at the start of the next part (not run in this one).
44. Keep the `subagent prompt rules` bullet in `AGENTS.md` in sync with what actually worked in this session (nine dispatches, one read-only mistake).
45. Re-read `desktop.nix` end to end once the `rpi3-ui` session lands its compositor choice, so the runbook and the fixture leg 2 do not drift.
46. Verify the Pi's 3-secret set again after the next sops write with `scripts/sops-value-types.sh --host rpi3-dns`.
47. Lower `BACKLOG_MAX_OPEN` only after a real shrink (open rows 3586 over cap 3555).
48. Decide whether `tests/test-dns-blocker-render.nix` should carry a leg for the SD fix (today it is only in `negative-test-lints.sh`).
49. Add the SD fix to `FEATURES.md` (PARTIALLY DONE: in tree, unproven on a card).
50. Record in the runbook that `rpi3-image` and `rpi3-bootstrap-image` apps have never run.

## g) Questions (cannot be figured out by me)

1. Is there a niri desktop on the Pi's monitor, and does Super+T open a terminal? And is the parallel `rpi3-ui` session (labwc, mesa, Helium) yours, so that question is already being answered elsewhere?
2. evo-x2's DNS gateway: re-arm (restore the three parts of `platforms/nixos/system/dns-blocker-config.nix` from blob `dbcc3c40c`), or keep it off and rewrite the ten gateway fixture legs? `dns-blocker-render` is red until then.
3. Which PSU and cable are on the Pi, and may the closure copy run as a stress test while you watch?

## Evidence paths

- `~/.cache/rpi3/fixture-3.log`, `negtest-sdimage.log`, `lints-master.log`, `expand-execstart-script.txt`, `todo-gate-before.log`, `todo-gate-after.log`, `features-edit.sed`
- `~/.cache/systemnix-forensics/rpi3-card-2026-12-03/README.md`
- Daemon commits of this session: `48a11416c`, `d28c90f98`, `476587c7b`, `94f6de287`, `616b1fd15`, `313b64b59`, `9abd65838`, `2151d85bf`, `ce51202bf`

## Self-review

- Scope: only this session's work; nothing researched beyond it.
- Unverified by me: the `niri-session` wording (b3), the PSU row in `stability.md` (f37), the line numbers in `AGENTS.md` after later daemon commits.
- The Pi was not touched. No secret value appears in this file.
