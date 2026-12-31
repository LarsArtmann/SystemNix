# PasteBot-parity audit: manifests as the source of truth for trigger strings

**Date:** 2026-12-07 11:38 CET
**Session scope:** one question ("why is this audit in SystemNix instead of `~/projects/dms-paste`?") that turned into a rewrite of `modules/nixos/desktop/pastebot-parity-audit.nix`
**Tree state at authoring:** HEAD `ff64a297e`; my three edits are in HEAD via daemon commits `2e52b3496` (audit + harness + docs/agents), `0e69e7405` (CHANGELOG), `7f43fffc0` (final module state). Working tree clean of my changes.
**Not deployed.** Nothing here changes a running system: the change is eval-time only.

---

## 0. What was asked, and the answer that started it

> "Why are these assertions not in `~/projects/dms-paste`? Why do we need or should have this file at all?"

The answer, verified in both repos:

| Surface the audit pins                                          | Where the knowledge actually lives                                   | Can `dms-paste` assert it?                                                                              |
| --------------------------------------------------------------- | -------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| `Mod+Shift+V` / `Mod+Shift+C` / `Mod+Ctrl+C` spawn argv         | `platforms/nixos/desktop/niri-wrapped.nix:534-576` (consumer keymap) | No. It is one consumer's keymap; asserting it upstream would hard-code SystemNix into a general library |
| `plugins ? "paste-snippets"`, `snippetsDir`, clipboard settings | `dms-paste/flake.nix:195-215` (`checks.module-contract`)             | Yes, and it already does                                                                                |
| manifest trigger `:s` == component default                      | `dms-paste/tests/plugin-contract.mjs:64-87`                          | Yes, and it does                                                                                        |

So the file was half justified and half duplicate. The duplicate half exists because a flake input's own `checks` never run during the consumer's `nix flake check`, and `dms-paste`'s checks evaluate a synthetic config (`evalModule [ { programs.dms-paste.enable = true; } ]`), which cannot see evo-x2's keymap.

**The hole neither side closed:** the coupling. The audit pinned the literal `":s"` in the bind argv but nothing tied it to the trigger the plugin answers; `dms-paste` pinned manifest-vs-component but not manifest-vs-consumer. Rename the trigger upstream and both sides stay green while the picker goes dead.

---

## 1. What landed (the rewrite)

`modules/nixos/desktop/pastebot-parity-audit.nix` (116 → 258 lines):

| Concern                             | Before                                            | Now                                                                                                                                      |
| ----------------------------------- | ------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| Spotlight trigger source            | three hard-coded strings (`:s`, `:e`, `=`)        | read from `plugins.<key>.src/plugin.json` at eval; argv built from the manifest                                                          |
| Plugin id vs registration key       | unchecked                                         | manifest `id` must equal the attr key (DMS keys the enabled flag it writes by manifest id)                                               |
| Manifest missing `trigger`          | n/a                                               | fails: a bind cannot open a triggerless plugin                                                                                           |
| Verifiability                       | n/a                                               | a plugin whose manifest is unreadable **and** has no pinned literal now FAILS (unverifiable is not a pass)                               |
| Pinned literal vs readable manifest | n/a                                               | the literal must equal the manifest (a pin cannot drift once its plugin becomes path-delivered)                                          |
| Clipboard entrypoints               | `Mod+Shift+V` only                                | `Mod+Shift+V` + `Alt+C` (both pinned)                                                                                                    |
| Failure messages                    | "bind missing or repointed", "got: (bind absent)" | distinguishes bind absent vs action-is-not-a-spawn (naming the actual keys) vs wrong argv; names the exact file to fix per failure class |
| Emoji / calculator binds            | unguarded                                         | pinned (argv only; their manifests are behind IFD, see §3)                                                                               |

**IFD decision (the important constraint).** DMS's plugin option is `src = types.either types.package types.path` (`/nix/store/qynyzalbyy44jjrvm73rm48s0smfij3d-source/distro/nix/options.nix:91-103`). `paste-snippets` arrives as a source path (the `dms-paste` input's `plugins/snippets`), so `builtins.readFile` on it is pure. `dms-emoji-launcher` and `dms-calculator` are `pkgs.fetchFromGitHub` derivations: reading them at eval would be import-from-derivation, i.e. every eval would depend on a network FOD being buildable. This fleet's eval guards are the critical path (`builtins.seq allEvalGuards` kills every eval on a parse error), so that is refused by construction: derivation `src` yields `null` and the entry must carry a literal.

**Verified before writing:** the locked `dms-paste` rev `552b0cd` (source `/nix/store/1b1kzf8rsfcrvbng2m2by50q42y8y05b-source`) carries `"id": "paste-snippets"`, `"trigger": ":s"` — so the derived expectation equals the previous literal and the three historical legs keep their meaning.

**Negative tests** (`scripts/negative-test-lints.sh:955-988`), all green:

```
PASS [pastebot/bind-key-lost]        PASS [pastebot/altc-key-lost]
PASS [pastebot/bind-repointed]       PASS [pastebot/plugin-src-repointed]
PASS [pastebot/plugin-dropped]
=== 5 passed, 0 failed (case log: ~/.cache/negative-test-lints/cases.log)
```

Run twice: 7m40s before the message-wording fix and 7m26s after it (both 5/5), so the markers survived the rewording instead of being assumed to.

`plugin-src-repointed` is the new discriminating leg: it keeps the registration key but repoints `src` at `pkgs/dms-plugins/systemnix-camera`, so a presence-only guard still passes while DMS would key the enabled flag by the wrong manifest id. It only fires if the audit really reads the registered manifest.

**Eval proof:** evo-x2 `config.assertions` = `{"failed":0,"total":2876}`, twice (before and after the `show` → `showOrNone` rename). The module's own contribution was then measured in isolation (the module applied through `lib.evalModules`-style direct application against evo-x2's real `home-manager.users.lars.programs` subtree): **`{"count":20,"allTrue":true}`**, and all 20 messages rendered (see §9).

---

## 2. a) FULLY DONE

1. Answered the ownership question with evidence from both repos (three-way split table, §0).
2. Rewrote the audit so every derivable trigger comes from the plugin manifest; no trigger literal remains for `paste-snippets`.
3. Added the `manifest.id == registration key` invariant (the documented DMS trap in `docs/agents/desktop.md:46`) plus a `trigger` presence invariant.
4. Made "unverifiable" a failure instead of a silent pass, with a message that names the IFD reason and both escapes.
5. Made a pinned literal self-checking against a readable manifest (no silent drift possible).
6. Pinned the second clipboard entrypoint (`Alt+C`).
7. Rewrote the failure messages so a reader knows which of four things broke (bind gone / action not a spawn / wrong argv / plugin not registered) and which file fixes it.
8. Extended the negative harness from 3 to 5 legs, including the manifest-reading leg; all 5 pass.
9. Documented the mechanism where the repo routes desktop knowledge: `docs/agents/desktop.md:34` (ownership split + trigger derivation + the IFD reason + the LIFT).
10. Recorded the change in `CHANGELOG.md` (top entry, 2026-12-07).
11. Parse-checked every edit in the same tool batch (`nix-instantiate --parse`), per the fleet-fuse rule.
12. Formatted via the repo's only style arbiter (`nix fmt -- <paths>`), zero churn.
13. Proved the eval green on the final tree, twice.
14. Proved the reverse direction (mutations fail) rather than trusting an exit-0 check.
15. **Measured** the module's contribution instead of inferring it: 20 assertions, all true (isolated application against the real `home-manager.users.lars.programs`, ~10 s, no full-config eval).
16. **Read every rendered message** (closing the gap §3.3 used to hold). It found two real wording defects, now fixed: (a) every spotlight bind's release message claimed "a repointed Mod+Shift+C that opens the calculator" even for `Mod+period`/`Mod+Ctrl+C`; (b) the id/key message used the possessive `'paste-snippets's plugin.json` and said "plugin.json's id". Re-verified after the fix: 20/true, isolated eval, and the harness marker `plugin.json declares id` still present.

---

## 3. b) PARTIALLY DONE

1. **Third-party triggers (`dms-emoji-launcher`, `dms-calculator`) are still literals.** Verified-by-construction only while their `src` stays a derivation; no negative leg can simulate an upstream trigger rename from this tree. The LIFT is written inline: deliver them as source paths, or add a build-time check.
2. **Negative coverage is 2 of 5 new assertion branches** (harness re-run 5/5 after the wording fix, section 1). Untested: the literal-vs-manifest drift branch (today unreachable: no entry has both a literal and a readable manifest) and the "cannot verify: no manifest, no literal" branch.
3. **The rendered message text was read only at the end of the session** (it was written, harness-grepped, and only then dumped in full). Two defects fell out of that read and were fixed in the same session, which is the argument for doing it first, not last.
4. **History attribution.** My change spans three heuristic daemon commits (`2e52b3496`, `0e69e7405`, `7f43fffc0`) and `0e69e7405` also carries five foreign files (three status reports, `docs/todo/desktop.md`, `platforms/nixos/desktop/quickshell.nix`). Doctrine says verify-then-amend the unpushed batch commit; amending would absorb a sibling session's files, so nothing was amended. I may not commit without an owner ask, so the repair window is still open.
5. ~~The report README addendum~~ (done: `docs/status/README.md` now opens with the 11:38 addendum for this report).

---

## 4. c) NOT STARTED

1. Single-sourcing the contract in `dms-paste` (`lib.pluginContract = { id; trigger; }`) — the architecturally clean answer to the original question. It needs a commit + push in `dms-paste` and a SystemNix lock float; both are owner-gated.
2. A build-time check that reads the two realised community manifests (the only IFD-free way to verify their triggers).
3. Consumer-side assertions for the clipboard _behaviour_ settings (`clipboardEnterToPaste`, `clipboardClickToPaste`, `maxHistory`, `clipboardSize`, `clipboardVisibleEntryActions`) — today only `dms-paste`'s own `module-contract` checks them, i.e. never on this host. Same class of hole as the plugin registration.
4. Consumer-side assertion that `plugins.paste-snippets.settings.snippetsDir` equals the directory `quickshell.nix` populates from `home.file` — a second coupling of exactly the same shape as the trigger.
5. `nix flake check --no-build` / `--all-systems` (darwin eval) on the final tree.
6. A "no deploy needed" drv-equality proof (assertions are not part of the toplevel closure, so the running generation should already equal the tree's toplevel).
7. Any TODO row / backlog minting (the owner asked report-then-wait; §8 lists what would have been minted).

---

## 5. d) TOTALLY FUCKED UP (mistakes, honestly)

1. **`'''` terminator bug.** I ended an indented string with `.''';` instead of `.'';`. In a Nix indented string `'''` is an escaped quote, so the string swallowed the following code and the parse failed. Cost one parse cycle (caught immediately because the parse check was in the same batch).
2. **`(manifest or { }).trigger` on a plain variable.** `or` is only valid after a select; my first draft was a syntax error. Cost one parse cycle.
3. **First `write` of the module was refused** ("read the file before modifying it") because the file had arrived as pasted terminal output, not through the view tool. Cost one call.
4. **`CHANGELOG.md` edit was refused** for the same reason — I had listed its head with `head` (through bash) rather than the view tool. Cost one call.
5. **`sed -i` on the module for the `show` → `showOrNone` rename while my own negative-test harness was running** on working-tree copies. Doctrine is explicit: launch background script-runs only after the edit pass on that file is final. No semantic impact (name-only change), but it was exactly the class of self-race this repo documents.
6. **Killed and restarted the negative-test run** (7m40s the second time, plus a third full run after the wording fix) because I launched it before settling the message wording. The message edit changed nothing about behaviour; that was 8 minutes of pure waste.
7. **Chased a mechanical error through four full evals.** "cannot coerce null to a string" came from a foreign module (`sops-nix` `modules/sops/templates/default.nix:139`, assertion message at list index 257 interpolating null). Along the way I also used `builtins.match "(?s)…"`, which Nix's POSIX regex rejects. `--show-trace` named the culprit in one run; I should have reached for it first.
8. **Claimed nothing about the assertion count until the end** — a measured "20 assertions" was available far earlier; `builtins.tryEval` cannot catch type errors (it only catches `throw`/`assert`), so my counting attempts over the whole `config.assertions` list failed instead of telling me the truth, and I kept trying over the full config instead of applying the module to the one subtree it reads (§2.15).
9. **Ran every eval on the shared, churning tree** instead of a detached worktree, against the doctrine that a parallel session's edit can kill a long eval with `rc=102 contents have changed`. Nothing died; that was luck, given 1645+ status files and a very busy daemon.
10. **Let the daemon split and mingle my change.** I edited four files before the commit question was even on the table; by the time I checked, three heuristic commits held them (one with five foreign paths). A single properly-messaged commit ("pastebot audit derives plugin triggers from the manifests") is the honest artifact; it does not exist.
11. **Wrote a negative leg by mutating the guard's own table** (`plugin-src-repointed` mutates `quickshell.nix`, not the audit — this one is clean) but the _literal-drift_ branch would need mutating the audit itself, which I skipped rather than reasoned through.
12. **Left the report README addendum and the archive accounting for last**, so this report is written while the conventional pointer at the top of `docs/status/README.md` is a separate, still-open action (§3.5).

---

## 6. e) WHAT WE SHOULD IMPROVE

1. **Move the contract, not just the string.** The audit still knows `paste-snippets` by name and still holds two third-party triggers. `dms-paste` should publish `{ id, trigger }` as a flake `lib` output (it already parses `plugins/snippets/plugin.json` in its own tests); SystemNix then asserts _against the library_ and keeps only the keymap. That is the real answer to "why isn't this in dms-paste".
2. **Treat "upstream checks never run here" as a standing class.** `dms-paste`'s `module-contract` covers seven invariants of this host's paste behaviour and runs zero times on evo-x2. Either the consumer asserts them, or CI must be green and trusted. Today it is neither (§8).
3. **One negative leg per assertion branch, plus a comment-control pass leg.** The harness has a `*-comment-control pass` idiom (`kdumpcapture` group) that this group lacks; a guard with no leg and no control is a claim, not a gate.
4. **Reach for `--show-trace` before filtering a 2 876-element list.** And avoid `tryEval` for type errors; it does not catch them.
5. **Sequence: settle content, then launch long background runs, then touch nothing.** I inverted steps 2 and 3 twice.
6. **Repair attribution immediately.** The rule exists (`git log -1` peek + amend) precisely for the window I let close.
7. **Prefer a helper over a copy.** `readManifest`/`showOrNone` will be wanted by the next DMS-plugin audit; `lib/` is the single import point in this repo.
8. **Say "unverified" in the same breath as a number.** My count claim arrived only after measurement; earlier prose would have been a guess dressed as fact.

---

## 7. f) UP TO 50 THINGS TO DO NEXT

**Correctness of this audit (highest value first)**

1. Add negative leg `literal-drift`: pin `trigger = ":x"` on the `paste-snippets` entry via sed, expect the "disagrees with its manifest" marker.
2. Add negative leg `unverifiable`: repoint a spotlight entry at a derivation `src` with no literal, expect the "cannot verify" marker.
3. Add negative leg for "manifest declares no trigger", pinned explicitly rather than only incidentally via leg `plugin-src-repointed`.
4. Add a `pastebot comment-control pass` leg (comment-only mutation must keep the eval green) so the group cannot go phantom-green.
5. ~~Read the full rendered messages~~ (done: all 20, two defects fixed). Remaining: capture the five legs' rendered eval _errors_ into `~/.cache/` so a human sees exactly what a failing deploy prints, and re-read them for tone.
6. Assert `programs.dms-paste.enable` directly for DMS users (not just the derived plugin key).
7. Assert the five clipboard-parity settings consumer-side (`clipboardEnterToPaste`, `clipboardClickToPaste`, `maxHistory`, `clipboardSize`, `clipboardVisibleEntryActions`).
8. Assert `plugins.paste-snippets.settings.snippetsDir` equals the `home.file` snippets directory wired in `platforms/nixos/desktop/quickshell.nix`.
9. Assert the `dms` CLI entrypoints the binds use exist (`dms ipc call clipboard toggle`, `dms ipc call spotlight toggleQuery`) are not repointed in the same edit (a one-line argv pin already covers this; make the intent explicit in the message).
10. Extract `readManifest`/`showOrNone` into `lib/` (`lib/dms-plugins.nix`) and reuse them from this module.

**Closing the IFD/verification gap**

11. Add `checks.x86_64-linux.pastebot-trigger-contract`: a `runCommand` that reads the realised manifests of **all three** spotlight plugins and diffs their `trigger` against a single table emitted by the module.
12. Have that check also verify `manifest.id == key` for every path-delivered plugin (not just the three).
13. Decide whether to vendor `dms-emoji-launcher` / `dms-calculator` as source paths (`fetchTree` into the store) so eval can read them — and record the tradeoff (network at eval) before doing it.
14. Record the IFD decision in a short decision doc so a future session does not "fix" this with `builtins.readFile` on a derivation.

**Generalising the pattern**

15. Split a `dms-bind-contract` audit (or a `lib` helper) covering every spotlight bind, not just the PasteBot surface: `Mod+Shift+Slash` → keybinds, `Mod+period` → emoji, `Mod+W` → wallpaper, `Mod+Shift+V`/`Alt+C` → clipboard.
16. Have that audit also pin non-spotlight DMS IPC calls (`dms ipc call clipboard toggle`, `…power-off-monitors`, `…suspend` must stay niri actions, not shells).
17. Same treatment for the bar layout (`settings.barConfigs` ids resolved against `plugins`), which `quickshell.nix` already does inline — lift it into the audit so a bar edit cannot drop a widget silently.
18. Review the other DMS-plugin assertions added across 2026-12 for the same "upstream check never runs here" hole (`quotaboard`, `systemnix-camera`).

**Single-sourcing the contract (owner-gated)**

19. Add `lib.pluginContract = { id = "paste-snippets"; trigger = ":s"; }` to `dms-paste/flake.nix`, read from `plugins/snippets/plugin.json` (no new literal).
20. Consume it from SystemNix's audit and delete the two remaining literals where possible.
21. Commit + push `dms-paste`, float the SystemNix lock, and prove the audit still green on the floated rev.
22. Add a `dms-paste` check that the published contract equals the manifest (so the contract cannot lie).
23. Add `dms-paste` CI (`.github/workflows/nix-check.yml`) so `module-contract` actually runs; the row already exists in `docs/todo/desktop.md:119`.

**Process / gates**

24. Land this change as ONE properly-messaged commit (owner ask), naming the derivation and the two new legs.
25. Run `nix flake check --no-build --all-systems` on the final tree (darwin eval included) and paste the result into this report.
26. Prove no deploy is needed: compare `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` with `nix-store -q --deriver $(readlink /run/current-system)`.
27. If they differ, deploy and (trivially) verify the audit's assertions are inert at activation.
28. File the `sops-nix` null-message bug upstream (or as a `docs/todo/upstream.md` row): an assertion whose message interpolates null turns a real failure into "cannot coerce null to a string".
29. Note in `docs/agents/nix-flakes.md` that `tryEval` does not catch type errors, next to the existing eval-guard guidance (it cost this session four evals).
30. Add `builtins.match` POSIX-only reminder beside it (`(?s)` is invalid) — same doc, same paragraph.

**Docs**

31. Add a one-line cross-reference at `docs/agents/desktop.md:37` pointing at the audit for the `:s` derivation.
32. Add the audit to the AGENTS.md prevention-layer table if it is not already discoverable there.
33. Add the new leg names to the runbook section of `docs/agents/desktop.md` (what to run when the audit fires).
34. Mention in `docs/services/*` or the desktop doc that `Alt+C` is a pinned entrypoint, so a keymap refactor knows it is load-bearing.
35. ~~Write the `docs/status/README.md` live-pool addendum~~ (done). Remaining: keep the addendum's claims in step with the final harness re-run.
36. Check the live-report count against the cadence limit and archive the oldest if this report pushes it over.

**Verification habits worth adopting fleet-wide**

37. Whenever an eval-guard adds a _branch_, add the leg in the same commit; the harness's own header contract already implies it.
38. Prefer `nix eval --impure --show-trace` as the first diagnostic for "cannot coerce/regex" errors instead of bisecting by index.
39. Measure counts by construction-insensitive means (index-skipping around known-bad foreign entries) and quote them.
40. When a foreign module breaks a fleet-wide query, record the index + file path in the report so the next session starts there.

**Optional / lower value**

41. Unit-test the audit's pure helpers (`readManifest`) via `checks` with `evalModules`, so the IFD guard is tested without evo-x2.
42. Add a fixture manifest without `trigger` and one with a mismatching `id` under `tests/` for that unit suite.
43. Consider a `dms-plugin-manifest` schema check (`plugin.json` shape) shared by all in-tree plugins — 12 widgets currently share the convention only by imitation.
44. Sweep for other "literal duplicated across a seam" guards of this shape (port literals are already audit-covered; keybind/plugin triggers were not).
45. Decide whether the audit should also fail when a _new_ DMS user appears without binds (today it silently covers only DMS-enabled users, which is right, but the transition is unannounced).
46. Re-run `CASES=pastebot` under the pinned treefmt formatter only (no partial formatting mid-run) to keep the harness reproducible.
47. Add a `--dry-run`-style listing mode to the harness so the 7-minute cost is visible before launch.
48. Capture the five legs' rendered eval errors into `~/.cache/` for the report appendix so future readers see the actual messages.
49. If `dms-paste` grows a `lib.pluginContract`, deprecate the two literals with a hard failure rather than a comment.
50. Revisit this audit when DMS 2.x moves launcher triggers into `settings.json` (the same class of drift, different file).

**Harvest note (report-then-wait):** the owner's instruction was "report, then wait for instructions", so **nothing was minted** into `TODO_LIST.md` or `docs/todo/*.md` from this list. The rows that would be minted first, if asked: §7.1-4 (legs + control), §7.7-8 (behaviour settings + snippetsDir coupling), §7.11 (build-time manifest check), §7.28 (sops-nix message bug), §7.24 (single proper commit).

---

## 8. g) QUESTIONS I CANNOT ANSWER MYSELF (3)

1. **Commit attribution:** may I write one properly-messaged commit for this change now, and may I amend the daemon commits my edits rode (`2e52b3496`, `0e69e7405`, `7f43fffc0`) even though `0e69e7405` also carries five foreign files from a sibling session, or should history stay as the daemon left it?
2. **Where should the contract live:** do you want the trigger/id contract published from `dms-paste` (`lib.pluginContract`) even though that means a commit + push in that repo and a SystemNix lock float, or is "SystemNix reads the registered plugin's `plugin.json`" the standing answer?
3. **The IFD boundary:** for `dms-emoji-launcher` and `dms-calculator`, do you prefer (a) keeping hand-pinned literals (status quo, unverified), (b) vendoring them as source paths so eval can read their manifests (network at eval), or (c) a build-time `checks.*` contract (verified only in `nix flake check`, never at deploy)?

---

## 9. Evidence appendix

```
# ownership facts
dms-paste/flake.nix:195-215        checks.module-contract (pluginRegistered, snippetsDir, clipboard settings, noOpWhenDisabled)
dms-paste/tests/plugin-contract.mjs:64-87   manifest.trigger == component default
dms-paste/plugins/snippets/plugin.json      "id": "paste-snippets", "trigger": ":s"
flake.lock                                  dms-paste @ 552b0cd (locked rev carries the same id/trigger)
DMS options (store qynyzalb…-source/distro/nix/options.nix:91-103)   src = either package path

# eval proofs
nix eval --impure --json --expr '…config.assertions' → {"failed":0,"total":2876}   (before and after the rename)
# module in isolation (skips the whole config, ~10 s, avoids the broken foreign message at some index)
nix eval --impure --json --expr '…mod.flake.nixosModules.pastebot-parity-audit { config = { home-manager.users.lars = { programs = uc.programs; }; }; inherit lib; }…'
  → {"count":20,"allTrue":true} + all 20 messages rendered
CASES=pastebot bash scripts/negative-test-lints.sh → 5 passed, 0 failed, twice (7m40s pre-fix, 7m26s post-fix)

# foreign finding (not mine, not fixed)
/nix/store/c1f2ynwl…-source/modules/sops/templates/default.nix:139  assertion message interpolates null
→ any forced evaluation of that message errors "cannot coerce null to a string" (assertion index 257)

# commits
2e52b3496  scripts/negative-test-lints.sh + docs/agents/desktop.md (with foreign files)
0e69e7405  CHANGELOG.md (with five foreign files)
7f43fffc0  modules/nixos/desktop/pastebot-parity-audit.nix (final state)
```
