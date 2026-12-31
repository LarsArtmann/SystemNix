# Status 2026-12-08 23:52: llama-chat request-aware bridge proven inside the nix sandbox (215/0 harness, 34 of 34 mutants, 59 of 59 routes), NOT landed, NOT deployed; two harness defects found and fixed

**PAUSED AFTER THIS REPORT, WAITING FOR OWNER INSTRUCTIONS (2026-12-08 23:52).** If another session reads this: the work is in flight in the detached worktree `~/.cache/llama-fix/wt`. Do not re-implement the bridge and do not touch that worktree. Resume from "f) Things to do next".

**Scope.** The request-aware llama-chat bridge (`modules/nixos/services/_llama-chat-bridge.nix` and its three test scripts), resumed at 16:34 after the previous segment (11:07 to 16:30). This segment: 16:34 to 23:52 CET.

**Pins (re-read them before relying on any of them).**

| Fact              | Value                                                                                                                                                                                                                 | Read at |
| ----------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------- |
| Worktree          | `~/.cache/llama-fix/wt`, detached at `8e8b1f816`, 8 files changed (2700 insertions, 122 deletions), all staged                                                                                                        | 23:38   |
| Shared tree       | HEAD `fcf77d0c8`, 74 commits ahead of the worktree base, clean on my 8 paths                                                                                                                                          | 23:48   |
| Drift on my paths | none since `795189644`; two auto-commits before it (`e61d8c6ef` llama-chat.nix `ctxSize` default, `f574cee05` llama-chat.md context paragraph), hunks that do not overlap mine (a 3-way apply has not been tried yet) | 23:48   |
| Live system       | generation 1043 (`67h6lzd4…`), deployed 2026-12-08 19:21:04 by another session (deploy log `2026-12-08_17-08-36`, 7948 s)                                                                                             | 23:48   |
| Live bridge       | `llama-chat@.service` of generation 1043 still runs `55knf4yq…-llama-chat-proxy-conn`, the gen-1042 bridge that gates before it reads: the request-aware bridge is NOT live                                           | 23:48   |
| Box               | io PSI some avg10 43.4 / avg60 39.7, load 37 at 23:47; avg10 43 to 71 and load 37 to 156 all segment                                                                                                                  | 23:47   |
| Listeners         | `127.0.0.1:8850`, `127.0.0.1:8851` (router up), `127.0.0.1:8107`                                                                                                                                                      | 23:47   |

## a) FULLY DONE (each line ran for real this segment)

1. **Re-pinned the state** (worktree, shared HEAD, generation, listeners, pressure) and read all five code files end to end before touching them: helper 685 lines, harness 1133, mutations 203, route table 221, check 321.
2. **Four defects found by reading, fixed before the first build.**
   - The check's policy grep for the single-model script (`psi-wait-gate|request-classify`) would have failed the never-evaluated check: the plain relay's journal line names psi-wait-gate too. It now matches the two executables (`-psi-wait-gate/bin/|-llama-chat-request-classify/bin/`).
   - The legs against the shipped scripts could not pass: the harness binds its fake router to 18861, the shipped scripts dial the backend port baked into them (8851). The harness takes `LLAMA_CHAT_HARNESS_BACKEND_PORT`; the check passes `igpu.services.llama-chat.backendPort` from eval, bound only inside the sandbox's own network namespace.
   - The 1800 s "backend not reachable" journal line claimed psi-wait-gate holds a cold load, which is false in the router posture (that backend has no start gate). `dial` is now a function of the reason; each posture names where to look (`journalctl -u llama-chat.service`).
   - The classifier's own `Connection: close` line ended in a bare LF while every replayed line is CRLF. It is CRLF now; harness expectation and mutation anchor follow.
3. **Host proof of the CRLF change**: harness with the built classifier patched to the one new line, `215 passed, 0 failed, 0 skipped` in 183 s.
4. **The flake check passes inside the nix build sandbox**: `nix build .#checks.x86_64-linux.llama-chat-accelerator --no-link -L`, rc 0 at 23:48:32 (started 23:33:45, 14 min 47 s including the daemon queue and three rebuilt instance derivations), output `/nix/store/nqbwvlj4rcw91gv38jlzphydjjf3qs6x-llama-chat-accelerator-check`.
   - harness on three instances of the helper: `215 passed, 0 failed, 0 skipped`
   - harness on the two scripts the units really ship: `31 passed, 0 failed` (six legs, all six started)
   - mutations: `36 legs, 34 mutants killed, rc 0`; both controls passed with 13 assertions each
   - route table against `pkgs.llama-cpp.src`: `59 routes checked, 0 failed`
   - Log: `~/.cache/llama-fix/check-build.log`.
5. **Sandbox defect found and fixed.** The first sandbox build (19:51, rc 1) ran the harness at `130 passed, 85 failed`: the nix build sandbox has no `/usr/bin/env`, so the fake router (a `#!/usr/bin/env bash` file the harness writes at build time) died with `bad interpreter` under socat `EXEC`, while the bridge scripts ran because `writeShellApplication` rewrites their shebang into the store. A 13-second diagnostic derivation showed it (`lo-sandbox-test2.nix`). Fix: socat runs the fake router as `"$BASH $D/backend.sh $D"`.
6. **Leg filter defect found and fixed.** `leg_wanted` matched with `*" $1 "` and no trailing star, a pattern that anchors on the end of the list: only the LAST leg of a filter was wanted. With the six-leg shipped subset only `single-storm` would have run (a hollow check), and the two mutation controls ran one leg instead of two. Now every membership test compares strings (`in_list`), and a run whose filter names N legs but starts M fails (`the filter names N leg(s) but M started`). Host proof: three-leg filter 20 passed, six-leg filter 31 passed, 0 failed each.
7. **Stress**: 30 runs of the seven never-gated legs (32 assertions each, 960 in total): 30 of 30 rc 0, 0 FAIL, 0 socat error lines, 0 "interrupted".
8. **Lints and format**: `shellcheck -S style` rc 0 on the three scripts; `statix` and `deadnix` checks rc 0 in the worktree; `nix fmt -- <8 paths>` changed 0 files; `nix-instantiate --parse` rc 0 on the three `.nix` files.
9. **Docs in the worktree**: heading date 2026-12-08, the CRLF sentence, one sentence on the readiness wait in "Dial and exit".
10. This report, the README addendum, and the IN FLIGHT clause on the queue row and its two library rows (see "Harvest log").

## b) PARTIALLY DONE

- **`checks.x86_64-linux.nix-import-lint` is red in the worktree, for a reason that is not mine**: 2 findings, both `platforms/nixos/rpi3/default.nix:346` and `:351` (NIL005, reference to the missing sops file `platforms/nixos/secrets/netbird-rpi3.yaml`). Summary line: `407 .nix files (404 used, 3 intentional orphans, 0 orphans)`. Already tracked in `docs/todo/services.md` ("rpi3 netbird enrollment", `[blocked:user]`). Not fixed here.
- **The check proves the bridge scripts, not the unit.** Socket activation, `StandardOutput = "socket"` and `wants`/`after` are pinned by eval cases and by `gatePolicyCheck`; no systemd unit was run with the new bridge.
- **The stress run used host-built instances from 15:36 with a hand-patched classifier**, not derivations from the final helper. The final helper's dial message is covered by the sandbox build only.
- **Docs are not final**: `DEPLOY_STATE_PLACEHOLDER` still sits at `docs/services/llama-chat.md:103`, and the Tests paragraph says "about six minutes" (sandbox: 14 min 47 s for the whole check including queue).
- **Nothing is in the shared tree.** Every result above is from the detached worktree.

## c) NOT STARTED

- Atomic port of the 8 files into the shared tree (3-way patch, new files staged first).
- Proof from a frozen worktree at the landed rev: `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath`, then the same comparison against the live deriver.
- `AGENTS.md`: the router bullet (request-aware bridge) and the sandbox `/usr/bin/env` lesson.
- TODO ticks (`TODO_LIST.md` queue row, `docs/todo/ai-stack.md` twin) and the UPDATE on the "exit 1 after 30 minutes" row: they wait for the deploy attempt.
- Deploy attempt through the normal path, live checks on `:8850`.
- Cleanup: worktree, `~/.cache/llama-fix/` (333 MB), `stash@{0}` in the shared repo (mine, superseded half-edit).

## d) TOTALLY FUCKED UP

1. **The previous segment never ran the check in the sandbox, and the first run failed on a harness defect** (no `/usr/bin/env`). I had only static checks (parse, shellcheck, host runs) before the first 5-minute build. The host harness could not see it.
2. **The leg filter bug sat in the harness for the whole previous segment.** It made the mutation controls and the shipped subset run fewer legs than they report. The summary "controls passed" was true and hollow.
3. **I nearly wrote a bash defect into `AGENTS.md`.** I built two probe scripts for the `*" $item "` pattern and was one step from "bash 5.3.20 matches only the last member" when the direct, eval-free probe showed the plain glob truth: a pattern that ends in a literal matches at the end of the string, on bash 5.2.37 as well. The defect was my missing trailing star. The repo's rule for commit messages ("tool X rejects Y needs a run") holds for lessons too.
4. **I misjudged the first dial as leaving a connection open** and was about to add `exec 3>&-`. Re-reading `until (exec 3<>…)` showed the connect runs in a subshell; nothing stays open.
5. **One edit call carried stray `\r` sequences inside the edit strings.** The tool matched on whitespace and the files came out right (0 CR bytes in all five, verified), but it was luck-shaped.
6. **Wall clock.** 16:34 to 23:52 for about 30 tool calls. One call was interrupted from 20:35 to 23:30. Load was 150+ at times.
7. **`/tmp/rt-list-store.txt` (the subagent slip from the previous report) is gone** without a decision from me (tmp cleaning, or another session).

## e) WHAT WE SHOULD IMPROVE

- Run a new or rewritten check in its real environment (the sandbox) at the first moment the files parse, not after every host leg is green. The host proves logic; the sandbox proves the derivation.
- A test runner's filter needs its own invariant. "Every name the filter asked for actually started" is cheap and would have caught defect 6 the day it was written.
- The repo needs the `/usr/bin/env` fact in `AGENTS.md`: every in-tree harness that execs a build-time script hits it, and the symptom (a silent peer) points at the wrong code.
- Measure the check's duration before a doc quotes it.
- On a box at this load, batch independent reads into one call and keep every one-liner in a script file under `~/.cache/`.

## f) Things to do next (12 real items)

1. Read this report and decide on g) 1 and g) 3 (landing and deploy).
2. Port the 8 files in one step: `git diff --cached HEAD -- <8 paths>` from the worktree, `git apply --3way` in the shared tree, new files staged before the module that imports them.
3. Rerun the lint trio at the landed rev (expect `nix-import-lint` red only for the rpi3 rows).
4. Frozen worktree at the landed rev; toplevel eval of `evo-x2`; compare the drv with the live deriver to say whether a deploy is needed.
5. One deploy attempt through `nix run .#deploy`. The entry pressure gate refuses at io PSI some avg10 of 20 or more (43 at 23:47). A deploy admitted takes one to two hours on this box (7948 s for generation 1043).
6. After a deploy: live checks on `:8850` (first line `HTTP/1.1 200 OK` on `/health`, `/v1/models` without a wait, no gate line on the socket, no failed `llama-chat@…` instance). Read the sudo journal for a manual stop before any completion request: one completion can start a 23.4 GB load.
7. Replace `DEPLOY_STATE_PLACEHOLDER` in `docs/services/llama-chat.md` with the real state; fix the duration claim.
8. `AGENTS.md`: router bullet plus the sandbox `/usr/bin/env` bullet.
9. Tick the queue row and its library twin only after a deploy; UPDATE the "exit 1 after 30 minutes" row (llama-chat half addressed by the leaving-client path, llama-vlm-cap half untouched).
10. Clean up: `git worktree remove --force ~/.cache/llama-fix/wt`, `trash ~/.cache/llama-fix/`, drop `stash@{0}` after confirming it is still mine.
11. Watch `journalctl -u 'llama-chat@*'` for a day after the deploy: exit codes 0, "holding a request" only for cold requests, "the client closed its connection" instead of failed instances.
12. Optional: one real socket-activated run of the new `llama-chat@` template on the host through a throwaway `extendModules` instance, if a root path exists for it.

## g) Questions I can not answer myself

1. **Deploy.** The entry gate refuses while io PSI some avg10 is 20 or more, and it has been above that all day. Should I keep trying the normal path at each resume and report the refusals, will you run the deploy yourself, or do you want a forced one? My default: normal path only, never `DEPLOY_FORCE_PRESSURE`.
2. **Budget exhaustion.** A cold request that waited its 180 s proceeds and starts the 23.4 GB load inside the storm (`--on-exhausted proceed`). Keep that, or flip to refuse for cold loads? My default: keep (a slow answer beats a dead client).
3. **Landing without deploying.** Once the 8 files are in the shared tree, whoever deploys next ships the new bridge (another session deployed generation 1043 today). Do you want it landed now, or held in the worktree until a deploy is in reach? My default: land now.

## Commands that worked

- Sandbox check (worktree): `nix build .#checks.x86_64-linux.llama-chat-accelerator --no-link -L` (log `~/.cache/llama-fix/check-build.log`); full log of the behavior part: `nix log /nix/store/<…>-llama-chat-bridge-behavior-check.drv`.
- Sandbox diagnosis (13 s): `nix build --impure --no-link --file ~/.cache/llama-fix/lo-sandbox-test2.nix -L` (a script written under `mktemp -d` exec'd directly prints `bad interpreter`).
- Host harness with a filter: `LLAMA_CHAT_HARNESS_LEGS=<legs> SOCAT=/nix/store/drsakfvw4mb6jvryljr0n9siq0999yi2-socat-1.8.1.3/bin/socat bash wt/tests/llama-chat-bridge-gate-harness.sh <main> <short> <single> <work-dir>`.
- Stress and the CRLF proof: `bash mgr/crlf-check.sh <from> <to>`, `bash mgr/stress.sh` (scratch, never tracked).
- Lints: `nix build .#checks.x86_64-linux.statix .#checks.x86_64-linux.deadnix --no-link -L`; `/run/current-system/sw/bin/shellcheck -S style tests/<3 scripts>`.
- Pins: `readlink /nix/var/nix/profiles/system`, `grep -h '^ExecStart=' /run/current-system/etc/systemd/system/llama-chat@.service`, `ls -t /var/log/systemnix-deploys/ | head -3`.

## Self-review and harvest log

- Every number in a) comes from a log file of this segment (`check-build.log`, `stress.out`, `crlf-check.out`, `lint-build.log`, `lint-build2.log`).
- What this report does not prove: that the unit works with the new bridge (no systemd run), that the port applies cleanly (not tried), anything about the live box beyond the pins.
- **Harvest: nothing minted.** Every follow-up in f) is a remaining step of the in-flight work. The queue row `TODO_LIST.md` "llama-chat router mode starves its own socket…" and its library twin in `docs/todo/ai-stack.md` carry an IN FLIGHT clause with this report's name; the `[blocked:deploy]` row "llama-chat and llama-vlm-cap proxy instances fail with exit 1 after 30 minutes…" carries an UPDATE clause for its llama-chat half. The one foreign defect found (nix-import-lint red on the missing rpi3 sops file) is already a row in `docs/todo/services.md`.
- Surfaces I did not touch: `CHANGELOG.md` (no queue row was ticked), `FEATURES.md`, `ROADMAP.md`.

## Post-report

Waiting for owner instructions. The worktree and its scratch directory stay in place until the landing decision.
