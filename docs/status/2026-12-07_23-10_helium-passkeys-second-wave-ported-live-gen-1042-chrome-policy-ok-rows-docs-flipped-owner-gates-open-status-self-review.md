
**Scope line.** This report covers ONE manager session, resumed at 12:06 and closed at 23:10 on 2026-12-07: the second half of the approved plan `docs/planning/2026-12-06_20-22_SUPERB-helium-passkeys-policy-fix-vault-reachability-and-regression-pins.md` (tasks T03, T07, T08, T12, T13.3, T15 to T18, T20), run as a manager session that dispatched Z.ai subagents (one file or one measurement per prompt) and ran single verification commands itself. It continues [status 2026-12-07 11:30](./2026-12-07_11-30_helium-passkeys-plan-executed-fix-in-tree-not-deployed-guards-green-second-wave-in-worktrees-subagent-pools-limited-status-self-review.md). At writing `git rev-parse --short HEAD` = `2fb9fb787` (22:45:19), master 18 ahead of origin, with other sessions' uncommitted files in the tree.

**Verified in this session (command and result):**

| Claim | How it was verified |
| --- | --- |
| The second wave is in master: render pin check, system-health lines, Gatus check, dead MV2 policy and hybrid flag dropped, dead `/etc/helium` twin dropped, extension id single-sourced, render-test leg updated | `git show --stat e5b9e79a7` (14:45:50): 14 files of this wave (README.md, docs/DOMAIN_LANGUAGE.md, flake.nix, flake/parts/checks/browser-policy-guards.nix new, lib/default.nix, lib/extension-ids.nix new, browser-policies.nix, dnsblockd-cert-trust.nix, gatus-config.nix, system-health.nix, packages/base.nix, programs/keepassxc.nix, configuration.nix, tests/test-dns-blocker-render.nix) plus two foreign `pkgs/infra-health` files that rode the daemon sweep |
| The wave landed in one command with its two new files tracked in the same command | `bash ~/.cache/helium-passkeys/apply-wave.sh /home/lars/projects/SystemNix stage` at `6bbb9a351` (14:38:12): `preconditions OK`, `WAVE_APPLIED_OK (12 nix files parse; flake import + README stamps verified)` |
| evo-x2 evaluates with the whole wave | `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` in the frozen worktree at `672a9d2bb` plus the wave: rc=0, `/nix/store/0rjzpg5sczmgfjwyqbzcdrnfvc6k5grn-…drv` (the same eval without the wave at `3f13ea89e` gave `3r83vq6vx3yxn1jy5q6yswm2rfk57605-…drv`) |
| darwin and rpi3-dns evaluate at the wave commit | in a frozen worktree at `e5b9e79a7`: `.#darwinConfigurations.Lars-MacBook-Air…toplevel.drvPath` rc=0 (`h7ki3md960qv60v81fvc5bz1kwjxix7g-darwin-system-…drv`, 21 s); `.#nixosConfigurations.rpi3-dns…toplevel.drvPath` rc=0 (`i2615ir51c485n5p99i5f8hp23drfh8x-…drv`). Both platforms import files this wave changed (`platforms/common/home-base.nix` imports `programs/keepassxc.nix`; `platforms/darwin/default.nix` imports `packages/base.nix`) |
| `checks.x86_64-linux.browser-policy-guards` is green, and red when the dead policy twin comes back | green: `/nix/store/h77j03448p51qdbpjp671h38qryngcsk-browser-policy-guards`, report line `{"heliumPolicyTwin":false,"passkeys":true,"passkeysFallback":true,"rejectedLnaEntries":[],"wrappedExtensions":[]}` (built by the worker in its worktree, then by me in the port worktree: same path). Red: with `"helium/policies/managed/dnsblockd-lna.json".text` re-added to the module the builder printed `browser-policy-guards: the rendered browser policies are wrong: {"heliumPolicyTwin":true,…}` and exited 1; the module was restored byte-identical (`RESTORED_OK`, sha256 compared before and after) |
| `checks.x86_64-linux.doc-counts` is green with the new Gatus count | `nix build --no-link --print-out-paths '.#checks.x86_64-linux.doc-counts'` in the port worktree at `672a9d2bb` plus the wave: rc=0, `/nix/store/sdddikcb0xn6jsk93dgwa7763b1s2cx0-doc-counts` |
| The Gatus endpoint count is 335 | `nix eval --json '.#nixosConfigurations.evo-x2.config.services.gatus.settings.endpoints' --apply 'builtins.length'`: 332 at `3f13ea89e`, 335 at `672a9d2bb` plus the wave (one endpoint is this wave's, one was added by another session between the 13:30 README stamp and 14:16 without a stamp). README lines 18 and 82 and docs/DOMAIN_LANGUAGE.md say 335 |
| BEFORE, on the generation that ran until 21:51 (`system-1041`) | `node ~/.cache/helium-passkeys/cdp-probe2.mjs <throwaway profile>` at 15:35, `browser: Chrome/158.0.8127.107`: `LocalNetworkAccessIpAddressSpaceOverrides=["192.168.1.200=public"] [Platform,Machine,Mandatory,Error,Value]` with `Error at LocalNetworkAccessIpAddressSpaceOverrides[0]: Value doesn't match format.`, `ExtensionManifestV2Availability=2 [Platform,Machine,Mandatory,Error,Value]` with `Unknown policy.`, and no policy row for the KeePassXC-Browser extension |
| The wave is live | `/run/current-system` = `/nix/store/crpx57rywykchxld3fy2pkc4bhcs86lq-nixos-system-evo-x2-…`, symlink time 21:51:00; newest profile link `system-1042-link` equals it; deploy log `/var/log/systemnix-deploys/2026-12-07_21-17-44.log`: `=== Summary: 149 passed, 14 warnings, 0 failed ===`, `✓ Boot-entry anchored: the loader's preferred entry boots the running system`, `deploy exited code=0 at 2026-12-07 22:28:11 after 4227s`. The deploy was another session's: it started 21:17:44 from HEAD `88d8c63e3` and its log line 13 reads `DEPLOY_FORCE_PRESSURE=2 set — proceeding into a trip-recent window` |
| Live policy files (read 21:54) | `env jq -c '.["3rdparty"].extensions.oboonakemofpalcgghocfoadofidjkkk' /etc/chromium/policies/managed/extra.json` gives `{"settings":{"passkeys":true,"passkeysFallback":true}}`; `env jq 'has("ExtensionManifestV2Availability")'` gives `false`; `/etc/chromium/policies/managed/dnsblockd-lna.json` is `{"LocalNetworkAccessIpAddressSpaceOverrides":["192.168.1.200/32=public"]}`; `/etc/helium/policies/managed/dnsblockd-lna.json` does not exist |
| Live wrapper and collector | `rg -c WebAuthenticationHybridTransport /nix/store/z73z56ak45snfc67f3fhxlky7hwawj6f-helium/bin/helium` (the deployed wrapper): no match; `/var/lib/prometheus-node-exporter/textfile_collectors/system_health.prom` at 21:53:48 carries `system_helium_passkey_policy_ok 1`, `system_keepassxc_running 0`, `system_keepassxc_proxy_alive 0` |
| AFTER, on `system-1042` (the plan's `chrome://policy` bar) | the same probe at 21:54:45: `LocalNetworkAccessIpAddressSpaceOverrides=["192.168.1.200/32=public"] [Platform,Machine,Mandatory,OK,Value]`, no `ExtensionManifestV2Availability` row; `cdp-probe.mjs` at 21:55:12: `KeePassXC-Browser \| oboonakemofpalcgghocfoadofidjkkk \| settings \| {"passkeys":true,"passkeysFallback":true} \| Platform \| Machine \| Mandatory \| OK \| Value`. Both probes ran on throwaway profiles, which were trashed afterwards with no leftover process |
| Gatus runs the new check and it raised no alert | `gatus.service` was stopped and started by the switch (deploy log lines 589 and 612); the new process started 21:52:27 (`ps -o lstart= -p 3697108`); `journalctl --since "2026-12-07 21:52:00" -t gatus` holds 298 lines at 23:07, 0 of them name the check, while 140 lines carry an initial alert for 18 other endpoints |
| `checks.x86_64-linux.dns-blocker-render` is red for a reason outside this plan | two builds in a worktree failed on ten gateway legs (`evo-x2 must keep the gateway ARMED (owner enablement 2026-11-06)` and nine more); `services.dns-blocker.gatewayEnabled` evaluates to `false` on the shared tree; the fixture is red on purpose until the owner's gateway ruling (`docs/todo/services.md`, row "Reconcile the dns-blocker render fixture with the gateway-disable decision"). The updated Local Network Access leg is not among the failing lines |
| Queue and library agree | `bash scripts/check-todo-system.sh` at 20:19: rc=0, `OK: TODO queue/library structure clean`, WARN 141 unharvested §f reports fleet-wide (137 at 11:33), none about these rows |

**NOT verified in this session, and why:**

- What the extension itself reads from `chrome.storage.managed` on the live generation. The probe found the KeePassXC-Browser service worker, but its evaluate call failed with `'Runtime.evaluate' wasn't found` (a script fault). `chrome://policy` reads the policy OK, and the 2026-12-06 A/B showed the extension reading the wrapper-free shape; the direct read on `system-1042` is still open.
- The Gatus verdict of the new check. Its status API answers `401 token is missing or invalid` on loopback and through the vHost, and this session has no token path. The journal evidence above is an absence of alerts, not a green read.
- `chrome://policy` in the owner's main profile. Only throwaway profiles were probed.
- That the running Helium process lacks the dead flag. The deployed wrapper has no such flag; the owner's browser was started before the switch and keeps its old command line until it restarts.
- The activation of the deploying session ended with exit 4 and its post-deploy check had 12 failures ([their report, 22:39](./2026-12-07_22-39_deploy-unblocked-gen-1042-landed-exit-4-three-failed-units-12-smoke-fail-services-down-io-storm-status-self-review.md)). The services it lists as down (monitor365-server, llama-chat, bank-sync, inboxclean-web, pim-sync) are not touched by this wave. I did not examine the failed units for a link to this wave beyond that list.
- Subagent edits (docs, rows, the check file's twin leg) were verified by their own commands and by my reading of their 5-line reports and diffs, not by a second run of each command.

**Related:** the plan above (section 13 now holds the upstream comment draft); the evidence report [status 2026-12-06 07:52](./2026-12-06_07-52_helium-passkeys-policy-inert-3rdparty-policy-wrapper-root-caused-ab-proven-keepassxc-chain-gaps-status-self-review.md); the annotated original [status 2026-10-05 13:51](./2026-10-05_13-51_helium-passkeys-keepassxc-session-and-self-review.md).

---

## Verdict

The fix is live. Generation 1042 (switched 21:51) renders the KeePassXC-Browser passkey policy without the `policy` wrapper, renders the Local Network Access override in the form Chromium 158 accepts, and carries none of the three dead artifacts (the MV2 policy, the hybrid-transport flag, the `/etc/helium` policy twin). Chromium agrees on a throwaway profile: `settings` reads OK for KeePassXC-Browser, where the previous generation showed no row at all. The regression class is pinned by an eval-time assertion, negative legs and a green flake check, and the chain is observable through the textfile and Gatus. CHANGELOG, the agent guides, FEATURES and the queue say so. Two things stay open and both are the owner's: the first Pocket ID login through the KeePassXC dialog, and the gates O1 to O6.

## a) FULLY DONE

| # | Item | Evidence |
| - | --- | --- |
| 1 | T07 render pin check, including a leg for the dead policy twin (beyond the plan: the plan's T18 leg had landed in a fixture that is red on purpose, see d1) | green and red builds, table above |
| 2 | T12 chain observability: three textfile lines and the Gatus check "Helium Passkey Policy" (alerts on the policy line only) | textfile lines live; Gatus restarted with the check and no alert |
| 3 | T15 extension id single-sourced (`lib/extension-ids.nix`, three sites) | `e5b9e79a7`; rows ticked on both surfaces |
| 4 | T16 dead MV2 policy dropped | live `extra.json` lacks the key; `chrome://policy` has no row |
| 5 | T17 dead hybrid flag dropped | deployed wrapper has 0 occurrences; running process not yet restarted |
| 6 | T18 dead `/etc/helium` twin dropped and pinned | file gone; `browser-policy-guards` red on its return |
| 7 | T03 deploy and live reads | generation 1042, deploy log above; this session forced nothing and deployed nothing itself: the deploy was another session's, started from a HEAD that contains the wave |
| 8 | T08 docs truth pass, twice (first "in tree, NOT deployed", then flipped to the live state) | CHANGELOG entry plus correction clause on the 2026-10-05 entry; `docs/agents/desktop.md` bullet; `AGENTS.md` bullet; FEATURES row (still 🟡 until the owner's ceremony); `docs/DOMAIN_LANGUAGE.md` term "Managed extension policy" and Gatus 335; annotations on the 2026-10-05 report |
| 9 | T13.3 upstream draft kept durably | plan section 13 (commit `93444419f`), with the version line corrected to the running binary |
| 10 | T20.1 rows on both surfaces: eval-check pin and extension id ticked; policy shape, chain observable and LNA format retagged, then ticked after the live reads; ceremony row, decrypt-overlay battery row and upstream row annotated | `scripts/check-todo-system.sh` rc=0 |

## b) PARTIALLY DONE

1. **T03.5 extension-side read.** `chrome://policy` reads OK; the extension's own `chrome.storage.managed` on the live generation was not read (script fault, see above).
2. **T12.6 Gatus green.** The check is loaded and silent; its own verdict was not read (API 401).
3. **T17.4 running command line.** The wrapper is clean; the owner's running Helium still shows the old command line until it restarts.
4. **T20.3 marker and T20.5 push.** The plan marker stays EXECUTING on purpose (the done bar needs the owner gates answered); the push happens right after this report lands.

## c) NOT STARTED (all owner-gated, untouched by design)

T04 (the ceremony), T09 and T10 (vault posture, O1), T11 (Quick Unlock polkit action, O2), T13.4 (owner files the draft, O3), T14 (second authenticator and import, O4), T19 (macOS parity, O5).

## d) TOTALLY FUCKED UP

1. **A pin inside a red fixture.** The render-test update for the dropped twin (worker S15) landed in `tests/test-dns-blocker-render.nix`, whose build is red on purpose until the gateway ruling. A leg there enforces nothing. Corrected the same afternoon: the twin leg moved into the green `browser-policy-guards` check (worker W2) with a red proof; the test leg and its header comment stay for the day the fixture turns green.
2. **A count chase on a hot line.** The README's Gatus anchor moved 332 → 333 → 334 → 335 inside 90 minutes (my +1, another session's unstamped +1, two stale worktree bases), and `doc-counts` was red once for a foreign FEATURES packages drift (61 asserted, 62 true) until that session fixed it (`677d24dcd`).
3. **The worker pool died mid-wave.** GLM-5.4 hit its 5-hour usage limit at about 15:35 and took three workers with it. One of them had already ticked the queue while its library twin had not started: the two surfaces drifted from about 15:45 to 16:23:57. Flash took over from 16:20.
4. **My first deploy waiter stopped on the wrong condition.** It treated "another deploy holds the lock" (four flock refusals between 18:36 and 18:43) as a stop signal; rewritten with calm checks, then stopped by hand at 22:07 once generation 1042 was live, because a later fire would have switched the box back to `e5b9e79a7`.
5. **Noise in another session's deploy.** Those two fire attempts (logs `18-36-30`, `18-42-28`) bounced on its flock and appear in its timeline; harmless, avoidable.
6. **Eval load during a storm.** I ran the proof evals and two check builds between 14:20 and 14:40, inside a window in which the memory guard tripped at 14:06, 14:09, 14:13 and 14:45.
7. **Platform checks after the port, not before.** darwin and rpi3-dns were evaluated only at 21:17, seven hours after the wave reached master. Both are green; the risk was real, because both platforms import files the wave changed.
8. **A dictated note made a false claim.** The upstream row's appended note said the row's "original text" named repositories that do not exist; the row named none (the wrong names were in the 2026-12-06 brief). Corrected in `88d8c63e3`.
9. **Time.** Nine hours of the session, of which about six were waiting on the deploy lane. Nothing in this plan caused the wait (guard trips every 2.5 minutes during storms, io PSI 40 percent with the disk 81 percent busy), and I did not force a deploy.

## Self-review: what I forgot, what I could have done better, what I can still improve

- **Forgotten:** the darwin and rpi3-dns evals before porting (d7); the extension-side read needs a working probe, and I dispatched the AFTER probes in an order that left `cdp-probe2.mjs`'s extension-page check without the downloaded extension.
- **Better:** evaluate every platform that imports a changed file before a port, not after; pair edits (queue and library) need one drift check right after both workers report; a waiter must never outlive the deploy it waits for.
- **Still to improve:** a tokenless read path for the Gatus status (agents cannot read a check's verdict); the `dns-blocker-render` fixture needs the owner's gateway ruling before any new leg in it means something.
- **A worker deviation:** one worker removed its own scratch copy under `/tmp` with `rm -rf` (outside the repo, no repo content involved) instead of `trash`.

## e) WHAT WE SHOULD IMPROVE

1. New pins go into a green check first; a red-by-design fixture is documented as such and gets no new leg until it is green.
2. Doc-count stamps should name the measured revision; today two sessions re-stamped the same line three times.
3. Queue and library edits are one item with two files in practice; run the gate immediately after both land, not an hour later.
4. Subagent budgets: one provider limit can kill most of a wave; keep a cheap fallback model armed from the start.
5. The deploy lane on this box refused every gated attempt for nine hours; a calm window shorter than the battery (22 minutes under storm) cannot be won, and forcing has its own cost (the forced deploy landed with exit 4 and 12 smoke failures).

## f) Things to get done next

Deliberately NOT harvested as new queue rows: the session's intake cap of three rows was spent at planning time, and every item below already sits on an existing row or in this report.

1. **Owner ceremony (T04), row "Live-verify KeePassXC passkeys in Helium" on both surfaces:** start KeePassXC, unlock the database, open `chrome://policy` in the main profile, log into Pocket ID through the KeePassXC dialog once.
2. **Owner gates:** O1 vault posture (rows "Decide KeePassXC availability for passkeys"), O2 Quick Unlock polkit action, O3 file or park the upstream draft (plan section 13), O4 second authenticator and import, O5 macOS parity.
3. After the next Helium start: confirm the running command line lacks `WebAuthenticationHybridTransport` (T17.4).
4. Read the extension's `chrome.storage.managed` on the live generation with a working probe (T03.5).
5. Read the Gatus verdict of "Helium Passkey Policy" with a token (T12.6).
6. Flip the FEATURES row to ✅ once the ceremony succeeded (T04.5).
7. The owner's gateway ruling, which also turns `dns-blocker-render` green again (foreign `[decision]` row in docs/todo/services.md).
8. Answer to the 22:39 report's question whether removing `/etc/helium/policies/managed/dnsblockd-lna.json` was intended: yes, it is this plan's T18 (Helium reads `/etc/chromium/policies` only; `browser-policy-guards` pins its absence).

## g) Questions I cannot answer myself

| Gate | Question | Default the plan assumes |
| --- | --- | --- |
| O1 | Vault posture: autostart with no idle lock (a), longer lock with autostart (b), or today's manual start (c)? | (a) |
| O2 | Register Quick Unlock's polkit action (the desktop password can unlock the vault)? | yes |
| O3 | File the `triggerUnlock` comment on keepassxreboot/keepassxc#10471, or wait for v2.9.0? | draft only |
| O4 | Register a second Pocket ID authenticator; import other passkeys into KeePassXC? | second authenticator yes, import undecided |
| O5 | macOS passkey parity? | undecided |
| O6 | The ceremony itself (T04.1 to T04.4) | owner hands |

## State at report time

- `HEAD` `2fb9fb787` (22:45:19) plus the daemon commits carrying the last worker round; master 18 ahead of origin before them.
- Live: `system-1042`, boot entry anchored, deploy log `2026-12-07_21-17-44` exit 0. The deploying session's report lists services still down after that activation; none belongs to this wave.
- The plan marker reads EXECUTING with the state in its line; it turns EXECUTED when the owner gates are answered or closed.
- Worktrees of this session: all ten removed (`git worktree list` shows none under `~/.cache/helium-passkeys/`). Patches, logs and the probe scripts remain under `/home/lars/.cache/helium-passkeys/` (volatile).
- No deploy waiter is armed by this session (`pgrep -af 'wait-and-deploy|deploy-when-quiescent'` empty at 22:09).
