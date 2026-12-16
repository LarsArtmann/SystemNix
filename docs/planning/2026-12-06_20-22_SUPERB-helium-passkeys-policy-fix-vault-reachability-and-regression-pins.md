# SUPERB: Helium passkeys: fix the inert policy, keep the vault reachable, pin the regression class

**Created:** 2026-12-06 20:22 CET (`date`), boot `9d597963`, HEAD `6e33b3360` (master, 3 ahead of origin, tree clean).
**EXECUTING (instance crush-manager-2026-12-15T1737, resumed 2026-12-15: T01-T03, T05-T08, T12-T13.3 and T15-T18 are LIVE; T09 T10 T11 T19 are IN TREE since ccc681c33 (2026-12-15, eight files, proven: selftest, probe, six legs, gate run in the real user manager), deployed 2026-12-15 22:14: T11 and the two gauges are LIVE and proven; T10's unit was INVALID as deployed (three `ExecStart=` lines, KeePassXC down from 22:14 to 04:26), and the one-line unit, `systemd-shape-audit` class 12 and an alert on the vault gauges are IN TREE since 2026-12-16, deploy pending (IO storm since 02:00), KeePassXC running through a transient unit; open: that deploy and its live proof T10.8, O3 decision, T04 owner ceremony, MacBook steps; 2026-12-16 09:30 CET, HEAD `70f90f290`):** executing (see AGENTS.md plan-execution tombstone)
**Status:** EXECUTING since 2026-12-06 22:20; the marker line above names the state at its timestamp (it replaced the template sentence that stood here until 2026-12-10 and still said "PLANNED. Not executing."). Done bar: section 12. Latest report: [status 2026-12-16 03:25](../status/2026-12-16_03-25_helium-passkeys-full-status-wave-deployed-22-14-keepassxc-unit-invalid-three-execstart-lines-keePassxc-down-polkit-reload-and-gauges-live-proven-what-was-forgotten-34-next-steps-3-questions.md) (the wave deployed at 22:14: T11 and the gauges live and proven, the `keepassxc` unit invalid as deployed; the one-line unit, the audit and the alert in tree since 2026-12-16); before it [status 2026-12-15 07:27](../status/2026-12-15_07-27_helium-passkeys-gate-selftest-10-of-10-in-sandbox-polkit-fix-redesigned-to-reload-if-changed-nothing-in-master-probe-evals-still-red-live-state-moved-since-12-12-status-self-review.md) (T10 and T11 completed in tree since `ccc681c33` on 2026-12-15, deploy pending; its polkit design was corrected the same day, see T11.5); before it [status 2026-12-10 19:31](../status/2026-12-10_19-31_helium-passkeys-gate-wave-proven-unported-in-cache-worktree-ini-pin-void-by-shallow-merge-owner-o3-open-status-self-review.md).
**Scope line:** one feature that does not work yet and the work that makes it work and keeps it working: the KeePassXC-Browser passkey policy in Helium, the vault it depends on, and the two other browser policies that fail silently in the same file. Every fact in section 1 comes from a command run on 2026-12-05 or 2026-12-06 and names its source. NOT checked for this plan: nothing was built, evaluated or deployed; the owner ceremony never ran; the macOS loader shape for `3rdparty` policies was not read.
**Related:** [status 2026-12-06 07:52](../status/2026-12-06_07-52_helium-passkeys-policy-inert-3rdparty-policy-wrapper-root-caused-ab-proven-keepassxc-chain-gaps-status-self-review.md) (the evidence), [status 2026-10-05](../status/2026-10-05_13-51_helium-passkeys-keepassxc-session-and-self-review.md) (the original shipping), [helium extension pipeline plan 2026-09-14](./archived/2026-09-14_18-59_helium-extension-pipeline-keepassxc-fix.md) (executed), [Pareto plan 2026-10-06](./2026-10-06_16-59_PARETO-1PERCENT-EXECUTION-PLAN.md) P21 (superseded items, section 11).

---

## 1. What was measured before this plan

| Fact | Value | Source |
| --- | --- | --- |
| Browser, vault, extension | Helium 0.22.5.1 (Chromium 158.0.8127.88), KeePassXC 2.8.0, KeePassXC-Browser 1.10.4.1 (newest upstream release, 2026-10-02) | `helium --version`, `keepassxc-cli --version`, installed extension dir, `gh api …/keepassxc-browser/releases` |
| What the tree renders | `3rdparty.extensions.<id>.policy.settings.passkeys = true` in `/etc/chromium/policies/managed/extra.json` | `cat` of the live file at 19:49 on 2026-12-06: keys under the extension id are `['policy']` |
| What Chromium does with it | The config-directory loader calls `LoadFrom` on the dictionary under the extension id: the entries there ARE the policies, so `policy` becomes one bogus policy that fails the extension's schema | Chromium `components/policy/core/common/config_dir_policy_loader.cc:149-157, 205-219` and `configuration_policy_provider_test.cc:387-391`, read at tag 158.0.8127.88 with `gh api` |
| What the browser reports | KeePassXC-Browser: "No policies set", `settings` "Not set." | `chrome://policy` in a throwaway profile under the live machine policy, 2026-12-05 |
| What the live profile says | The extension's stored settings carry `passkeys: false`; all 39 stored keys equal the extension's `defaultSettings` | `Local Extension Settings/<id>/000003.log` (mtime 2026-12-06 09:28) against `background/page.js:18-48` |
| A/B | Shipped shape: a fresh page keeps the native `navigator.credentials`. Wrapper-free shape: the page carries the extension override and `chrome://policy` reads `settings` OK | Private mount namespace with a bind-mounted policy file, fresh throwaway profiles H and I, 2026-12-06 06:20 to 06:27 |
| Second policy in the same pipeline | `LocalNetworkAccessIpAddressSpaceOverrides` = Error "Value doesn't match format" at `[0]` for the bare `192.168.1.200=public`; the same policy reads OK for `192.168.1.200/32=public` | `chrome://policy` 2026-12-05 (error) and 2026-12-06 19:5x (CIDR form, private namespace); policy definition at tag 158: `[cidr]=[public\|local\|loopback]` or `[ip-address]:[port]=…` |
| Third policy in the same pipeline | `ExtensionManifestV2Availability` shows "Unknown policy." on 158 | same `chrome://policy` page |
| Vault state at probe time | One `keepassxc-proxy` alive, no `keepassxc` main process; no YubiKey attached (hidraw: keyboards and mice) | `pgrep -af keepassxc` (argv redacted), hidraw uevent, 2026-12-05 20:3x |
| Why a closed vault falls back | 2.8.0 defaults: `Security/LockDatabaseIdle = true`, `LockDatabaseIdleSeconds = 900`; the extension's `passkeysRegister` and `passkeysGet` pass no `triggerUnlock`; every KeePassXC error shows a toast, then the native flow takes over | `src/core/Config.cpp:151-154` at tag 2.8.0; `background/keepass.js:624-693`, `content/passkeys-inject.js:64-96` |
| Where KeePassXC settings live | `~/.config/keepassxc/keepassxc.ini` is a home-manager store link with 3 keys (`ls -la`) | `platforms/common/programs/keepassxc.nix:24-33` |
| Quick Unlock | 2.8.0 ships `org.keepassxc.KeePassXC.policy` (`auth_self`); 0 of the 34 files in `/run/current-system/sw/share/polkit-1/actions/` are KeePassXC's; NixOS links that directory from `environment.systemPackages` | package dir listing, `grep -ic keepass` on the live actions dir, `nixos/modules/security/polkit.nix` (`environment.pathsToLink = [ "/share/polkit-1" ]`, no `extraDependencies` option in 8 store copies) |
| Hybrid transport flag | `WebAuthenticationHybridTransport` does not exist as a feature in 158; the wrapper still passes it | `device/fido/public/features.cc` at tag 158: 0 hits; `platforms/common/packages/base.nix:85` |
| No native alternative | Helium 158 on this host reports no user-verifying platform authenticator; hybrid transport and conditional mediation are available natively | `PublicKeyCredential.getClientCapabilities()` in the headless probe, 2026-12-05; research notes in `~/.cache/helium-passkeys/research/` |
| What is already rowed | 3 queue rows minted 2026-12-06 (policy shape fix, chain observable, LNA format fix) plus 4 library decision rows and 2 upstream rows; the intake cap of 3 new queue rows is spent for this session | `TODO_LIST.md:1297, 1315-1319, 481`; `docs/todo/desktop.md:208-211`; `docs/todo/services.md:1358` |
| Backlog at 19:53 | 3587 open rows (2459 ready); 5 of 9 GitHub workflows green; a red workflow is not a gate | `scripts/session-start-probe.sh` |

Three conclusions shape the plan:

1. The feature is one line away. The fix and its proof are small; the class of failure (a rendered policy that never reaches the browser) needs a gate that fails the deploy build, because CI is red and a render check proved nothing for two months.
2. A working policy only helps while the vault is open. Whether KeePassXC runs at login and when it locks is the owner's call; the plan carries a default and stops at that gate.
3. Nothing here is urgent enough to justify a risky deploy. The fix rides the deploy lane when it is free and is verified after the switch.

## 2. What already exists in the tree

| File | What it holds today | State |
| --- | --- | --- |
| `platforms/nixos/system/configuration.nix` (about lines 1322-1338) | `extraChromiumPolicies` with the `.policy` wrapper and a comment that documents the inert shape as working | to fix (T01) |
| `modules/nixos/desktop/browser-policies.nix` | the `extraChromiumPolicies` option, `ExtensionManifestV2Availability = 2`, no assertion on the `3rdparty` shape | to fix (T01, T16) |
| `platforms/nixos/system/dns-blocker-config.nix:302` | `localNetworkAccessOverrides = [ "${blockIP}=public" ]` | to fix (T05) |
| `modules/nixos/services/dnsblockd-cert-trust.nix` | option description naming the bare form, emission into `/etc/chromium` and `/etc/helium`, no format assertion | to fix (T05, T18) |
| `scripts/negative-test-lints.sh` | `eval_case <group> <name> <fail\|pass> <marker> <mutation>` against the evo-x2 toplevel, about 2 minutes per case | to extend (T02, T06) |
| `flake/parts/checks/ai-meter-guards.nix`, imported at `flake.nix:1909` | a check that reads `inputs.self.nixosConfigurations.evo-x2.config…` | precedent for T07 |
| `platforms/common/programs/keepassxc.nix` | 3 declared settings; everything else resets at each activation | owner gate (T09) |
| `platforms/nixos/desktop/niri-wrapped.nix:830-915` | user units with `After`/`PartOf`/`WantedBy = [ "graphical-session.target" ]` | precedent for T10 |
| `modules/nixos/services/system-health.nix:2052-2075`, `modules/nixos/services/gatus-config.nix:1363-1379` | the Helium duplicate-instance tripwire and its Gatus check | precedent for T12 |
| `platforms/common/packages/base.nix:85` | `--enable-features=…WebAuthenticationHybridTransport` | dead flag (T17) |
| `AGENTS.md` (Critical Rules), `docs/agents/desktop.md:116`, `FEATURES.md:205` | the rule, the domain detail and the honest status, corrected 2026-12-06 | to refresh after the fix (T08) |

## 3. Decisions

| # | Decision | Why |
| --- | --- | --- |
| D1 | Keep the managed policy and fix its shape; do not replace it with a local checkbox | Managed storage is the only way every Helium profile gets the setting. The policy replaces ALL local extension settings (`page.initSettings`), and the live profile's 39 stored keys are all defaults today, so nothing is lost; any later customization must be declared in the policy |
| D2 | The primary gate is an eval-time `config.assertions` in `browser-policies.nix`, with a negative leg; a flake check is the second line | CI is red, so an in-tree check is not a deploy gate; an assertion is evaluated by every evo-x2 toplevel eval and fails the deploy build itself (the 2026-11-29 freeze #67 lesson) |
| D3 | The Local Network Access value becomes `"${blockIP}/32=public"`, not an `ip:port` form | The CIDR form covers every port of the lie IP and read OK on Chromium 158 on 2026-12-06 |
| D4 | Vault posture default: autostart KeePassXC at login, no idle lock, lock with the session. OWNER GATE | It is the only posture in which a ceremony never meets a locked vault. It adds one prompt after login, which the owner removed once before (2026-10-06), so it is not applied without an answer |
| D5 | Register Quick Unlock's polkit action. OWNER GATE | It restores a shipped feature with no effect until the owner clicks its button, but it lets the desktop password unlock the vault, which is a security posture choice |
| D6 | Gatus alerts on the policy shape only, never on vault liveness | KeePassXC is closed most of the day by choice; an alert on that would page constantly |
| D7 | The fix deploys through `scripts/deploy-when-quiescent.sh --fire`; if the lane is busy it rides the next gated deploy and the row turns `[blocked:deploy]` | No fix here is worth a deploy into a storming or churning box |
| D8 | The probe scripts stay out of `scripts/` | The repo's scripts are zero-Python by doctrine and the DevTools client needs a runtime `scripts/` does not ship; the technique is documented in `docs/agents/desktop.md` and the scripts stay in `~/.cache/helium-passkeys/` (volatile) |
| D9 | `passkeysFallback = true` stays explicit | It states the contract: a KeePassXC failure hands the ceremony to Helium's native flow |
| D10 | MV2 and hybrid-flag cleanups are separate commits after the fix | Each is a revert on its own; mixing them into the fix would blur rollback |

## 4. Pareto breakdown

The plan is 768 minutes (12.8 h) in 20 tasks. The literal shares the template asks for are not reachable with this shape of work, so the table reports what is measured: the one-line fix is the 1 %, and it only turns into a result once it is deployed (T03) and the owner has logged in with it once (T04).

Result model, 100 points; the weights are judgment and are stated so they can be challenged:

| Outcome | Weight |
| --- | ---: |
| R1 Helium offers KeePassXC passkeys while the vault is open | 34 |
| R2 The owner's logins keep working and the first passkey lives in the vault | 9 |
| R3 The regression class cannot return silently (assertion, negative legs, LNA fix, render pin) | 16 |
| R4 A ceremony does not meet a closed or locked vault | 15 |
| R5 Docs, backlog and CHANGELOG tell the truth afterwards | 8 |
| R6 The chain is observable | 5 |
| R7 Upstream and resilience paths are decided | 4 |
| R8 Cleanup tail | 1 |

| Tier | Tasks | Effort | Share of effort | Result | Cumulative result |
| --- | --- | ---: | ---: | ---: | ---: |
| 1: the first slice | T01 to T04 | 180 min | 23 % | 50 | 50 |
| 2: the next slice | T05 to T08 | 162 min | 21 % | 24 | 74 |
| 3: the main body | T09 to T14 | 222 min | 29 % | 24 | 98 |
| 4: the rest, to 100 | T15 to T20 | 204 min | 27 % | 2 | 100 |

- **20 % that deliver 80 %:** T01 to T08 (342 min, 45 % of the effort, 74 points). The honest 80 % line is T01 to T10 (414 min, 54 %).
- **4 % that deliver 64 %:** not reachable. T01 alone is 4.7 % of the effort and 20 points in the tree; T01 plus T03 are 12.5 % and 34 points live.
- **1 % that delivers 51 %:** the one-line change in T01.2 (6 min, 0.8 %) is what flips the policy; the remaining 49 points of tier 1 are proof, deploy and first use.
- **The other 20 %:** T09 to T20, the vault, observability, upstream, resilience and cleanup.

## 5. Level 1: 20 tasks, 30 to 60 minutes each

Sorted by tier, then by what each task depends on. `Result/min` is the task's points divided by its minutes.

| # | Task | Result | Effort | Result/min | Needs | Done when |
| --- | --- | ---: | ---: | ---: | --- | --- |
| T01 | Fix the policy shape and add the eval-time assertion | 20 | 36 min | 0.56 | section 2 state | worktree eval renders keys `['settings']` under the extension id with `settings.passkeys == true`; both files parse in the same batch as the edit |
| T02 | Negative legs for the wrapper assertion | 7 | 54 min | 0.13 | T01 | `CASES=passkeypolicy bash scripts/negative-test-lints.sh` prints 2 PASS; shared-tree eval exits 0 with the T01 JSON |
| T03 | Commit, deploy, live proof | 14 | 60 min | 0.23 | T02 | live file carries `['settings']`; a throwaway profile shows the override and `settings` OK; rows ticked on both surfaces |
| T04 | Owner ceremony and first KeePassXC passkey | 9 | 30 min | 0.30 | T03 | Pocket ID login succeeds through the KeePassXC dialog; a Pocket ID passkey exists in the vault; FEATURES row is ✅ |
| T05 | Local Network Access override format | 7 | 30 min | 0.23 | section 2 state | rendered `dnsblockd-lna.json` equals `["192.168.1.200/32=public"]`; format assertion in place |
| T06 | LNA negative leg and live proof | 4 | 42 min | 0.10 | T05 | `CASES=lnaformat` prints 2 PASS; live file equals the CIDR form after the deploy |
| T07 | Render pin check | 5 | 48 min | 0.10 | T02 | `checks.x86_64-linux.browser-policy-guards` builds green; a local wrapper mutation turns it red |
| T08 | Docs truth pass | 8 | 42 min | 0.19 | T03 | CHANGELOG entry, `docs/agents/desktop.md`, `AGENTS.md`, FEATURES and the 2026-10-05 report annotation agree; gate rc=0 |
| T09 | Vault availability decision into settings | 7 | 36 min | 0.19 | O1 | rendered `keepassxc.ini` carries the declared lock keys |
| T10 | Autostart KeePassXC at login | 5 | 36 min | 0.14 | T09 (D4 = a or b) | one `keepassxc` after login; no second instance from the session restore |
| T11 | Quick Unlock polkit action | 3 | 30 min | 0.10 | O2 | `pkaction --action-id org.keepassxc.KeePassXC.unlockDatabase` prints the action |
| T12 | Chain observability | 5 | 60 min | 0.08 | T03 | textfile carries the three lines; Gatus "Helium Passkey Policy" green; no alert on vault liveness |
| T13 | Upstream draft: `triggerUnlock` for passkey requests | 2 | 30 min | 0.07 | O3 | draft verified at upstream HEAD and ready for the owner to file |
| T14 | Second Pocket ID authenticator and passkey import | 2 | 30 min | 0.07 | O4 | two authenticators on the Pocket ID identity; both decision rows closed on all surfaces |
| T15 | Single-source the extension id | 0.5 | 36 min | 0.01 | T03 | one constant, three import sites, rendered policy byte-identical |
| T16 | Drop the dead MV2 policy | 0.5 | 30 min | 0.02 | T03 | rendered JSON lacks the key; `chrome://policy` no longer lists it |
| T17 | Drop the dead hybrid flag | 0.25 | 30 min | 0.01 | T03 | wrapper builds; running cmdline lacks the flag |
| T18 | Second policy directory | 0.25 | 30 min | 0.01 | T03 | Helium's policy dir confirmed from its packaging; twin emission dropped or documented |
| T19 | macOS passkey parity | 0.25 | 30 min | 0.01 | O5 | owner decision recorded; if yes, the darwin policy renders in the macOS loader's shape |
| T20 | Close-out | 0.25 | 48 min | 0.01 | all | rows agree on both surfaces; status report harvested; marker EXECUTED; pushed |

Sums: 180 + 162 + 222 + 204 = 768 minutes.

### What each task contains

**T01.** The change is one level of nesting in `configuration.nix`: `"3rdparty".extensions."oboonakemofpalcgghocfoadofidjkkk".settings = { passkeys = true; passkeysFallback = true; };`. The comment above it is rewritten to say why. In `browser-policies.nix` the option description loses the `policy` example and gains an assertion over every `3rdparty.extensions.<id>` entry: an entry that carries a `policy` key fails eval with a message that names the loader and the fix. Fix and assertion land in ONE batch: the assertion alone would fail every evo-x2 eval in the tree.

**T02.** Two legs in `scripts/negative-test-lints.sh`: a `sed` mutation that reintroduces `.policy` (expects the assertion's marker) and a comment-only control (expects green). Each is a full evo-x2 eval, about 2 minutes.

**T03.** The port from the worktree to the shared tree, the pathspec commit, the deploy through the quiescent helper and three reads: the live file, a throwaway profile, the main-profile instance count. If a deploy is already in flight the task stops after the commit and the row turns `[blocked:deploy]`.

**T04.** The only steps that need the owner: a new Helium reads the policy at start, `chrome://policy` in the main profile, one Pocket ID login through the KeePassXC dialog, and a second Pocket ID passkey registered INTO the vault so the vault-first path succeeds.

**T05, T06.** `"/32=public"` in `dns-blocker-config.nix`, the option description and emission comment in `dnsblockd-cert-trust.nix`, an assertion on the entry shape, a negative leg, and the live read after the deploy.

**T07.** A `browser-policy-guards.nix` check on the pattern of `ai-meter-guards.nix`: the KeePassXC `settings.passkeys == true`, no `policy` key under any extension id, the LNA entry in CIDR form. One imports line in `flake.nix`.

**T08.** CHANGELOG (new entry plus a correction clause on the 2026-10-05 entry), `docs/agents/desktop.md`, `AGENTS.md`, FEATURES, a glossary term for the managed policy, an annotation on the 2026-10-05 status report, and a gate run.

**T09 to T11.** The vault posture (owner gate D4), the autostart user unit, and the polkit action (owner gate D5). Each is a small, separately revertable change.

**T12.** Three textfile lines beside the Helium tripwire and one Gatus check that alerts on the policy shape only.

**T13, T14, T19.** Owner-facing: the upstream draft, the second authenticator and the import decision, the macOS decision.

**T15 to T18.** Cleanup tail with one decision each; each lands as its own commit.

**T20.** Rows, status report, marker, gate, push.

## 6. Level 2: 97 micro-tasks, 12 minutes or less each

Each task's minutes are the exact sum of its micro-tasks. A micro-task is laid out as: check the premise, do, verify, record.

| ID | Micro-task | Min | Verify |
| --- | --- | ---: | --- |
| T01.1 | Re-read the policy block in `configuration.nix` (lines move; about 1322-1338) and `browser-policies.nix:99-139`; `git status` | 4 | both read; tree clean or foreign dirt noted in the task |
| T01.2 | `git worktree add --detach ~/.cache/helium-passkeys/wt HEAD`; drop the `.policy` level | 6 | `git diff` shows exactly that hunk |
| T01.3 | Rewrite the comment above the block (loader, inert since 2026-10-05, KeePassXC 2.8.0) | 8 | comment names `ConfigDirPolicyLoader` and the date |
| T01.4 | In `browser-policies.nix`: option description without the `policy` example, plus `config.assertions` rejecting `3rdparty.extensions.<id>.policy` | 8 | `nix-instantiate --parse` on both files in the same tool batch |
| T01.5 | In the worktree: `nix eval --raw .#nixosConfigurations.evo-x2.config.environment.etc."chromium/policies/managed/extra.json".text` | 10 | keys under the id are `['settings']`; `settings.passkeys == true` |
| T02.1 | Read the mutation grammar (`sed:<file>:s\|a\|b\|`) and the `tilecoverage` group in `scripts/negative-test-lints.sh` | 6 | the grammar is quoted in the task |
| T02.2 | Add group `passkeypolicy`, leg 1: mutation reintroduces `.policy` in `configuration.nix` → `eval_case … fail '<assertion marker>'` | 10 | lines present; `bash -n` clean |
| T02.3 | Add the control leg: comment-only mutation → `eval_case … pass ''` | 6 | lines present |
| T02.4 | Run `CASES=passkeypolicy bash scripts/negative-test-lints.sh` | 12 | 2 PASS: the fail leg throws the marker, the control stays green |
| T02.5 | `shellcheck scripts/negative-test-lints.sh` standalone (daemon commits skip the hook) | 6 | no finding |
| T02.6 | Port atomically: `git diff` from the worktree → `git apply` on the shared tree; parse both `.nix` files in the same batch | 8 | shared-tree diff equals the worktree diff |
| T02.7 | Prove the shared tree once at a quiescent moment | 6 | eval exits 0 and the JSON equals T01.5; rc=102 means churn, retry later |
| T03.1 | Commit the three files by pathspec; first `git log -1`: if the daemon already committed them and HEAD holds only these files, amend the message instead | 8 | `git show --stat HEAD` lists exactly the three files |
| T03.2 | Deploy preconditions: `pgrep -f 'bin/deploy'`, newest `/var/log/systemnix-deploys/*.log` tail, no eval-relevant mtime under 5 min | 6 | no holder, or hand over to it |
| T03.3 | `scripts/deploy-when-quiescent.sh --fire` | 12 | rc 0 and the anchor check passes; on a refusal stop here and retag the row `[blocked:deploy]` |
| T03.4 | Read the live file | 3 | keys under the id are `['settings']` |
| T03.5 | Throwaway-profile probe (fresh profile, policy-downloaded extension, iframe check, `chrome://policy`) | 12 | override active; `settings` OK |
| T03.6 | Kill leftovers by explicit PID, trash the profile | 4 | `pgrep -f 'helium-passkeys/probe-'` → 0; main-profile Helium mains → 1 |
| T03.7 | Tick "Fix the KeePassXC-Browser passkey policy shape …" on both surfaces; annotate the eval-check row | 8 | both files edited in one batch |
| T03.8 | Record the generation and deploy log name in the task | 7 | `readlink /run/current-system` and the log path written down |
| T04.1 | Owner: open a new Helium, start KeePassXC, unlock the database | 5 | KeePassXC main process exists |
| T04.2 | Owner: `chrome://policy` in the main profile | 3 | KeePassXC-Browser `settings` reads OK |
| T04.3 | Owner: Pocket ID login with the passkey button | 7 | KeePassXC dialog appears; login succeeds |
| T04.4 | Owner: register a second Pocket ID passkey into KeePassXC | 8 | two passkeys on the Pocket ID identity |
| T04.5 | Agent: record the outcome on the live-verify row (both surfaces); flip the FEATURES row | 7 | rows agree; FEATURES ✅ |
| T05.1 | `dns-blocker-config.nix:302`: `"${blockIP}=public"` → `"${blockIP}/32=public"` | 4 | one-line diff |
| T05.2 | `dnsblockd-cert-trust.nix`: option description (accepted shapes, the 2026-12-05 error) and emission comment | 8 | description quotes the 158 definition |
| T05.3 | Same module: assertion that every entry is `<cidr>=…` or `<ip>:<port>=…` with target `public`, `local` or `loopback` | 8 | parse in the same batch as the edit |
| T05.4 | Worktree eval of the rendered `dnsblockd-lna.json` | 10 | equals `["192.168.1.200/32=public"]` |
| T06.1 | Group `lnaformat`: mutation back to the bare form → `fail '<marker>'`; comment control → `pass` | 10 | `bash -n` clean |
| T06.2 | Run `CASES=lnaformat` | 12 | 2 PASS |
| T06.3 | Port to the shared tree; parse in the same batch | 6 | diff equals the worktree diff |
| T06.4 | After the next deploy: live file and a throwaway-profile `chrome://policy` read | 8 | policy row reads OK |
| T06.5 | Tick the LNA row on both surfaces; annotate the decrypt-overlay verify row | 6 | rows agree |
| T07.1 | Read `flake/parts/checks/ai-meter-guards.nix` (how it reads the evo-x2 config) | 8 | the accessor is quoted in the task |
| T07.2 | New `flake/parts/checks/browser-policy-guards.nix`, part 1: `settings.passkeys == true` and `passkeysFallback == true` for KeePassXC, and no `policy` key under any extension id | 8 | parse in the same batch as the edit |
| T07.3 | Same file, part 2: one Local Network Access entry ending in `/32=public` | 8 | parse in the same batch as the edit |
| T07.4 | One imports line at `flake.nix:1909` (in the worktree; parse in the same batch) | 6 | parse clean |
| T07.5 | `nix build .#checks.x86_64-linux.browser-policy-guards -L` in the worktree | 12 | build green |
| T07.6 | Mutate locally (reintroduce the wrapper), rebuild, restore | 6 | the check fails, then is green again |
| T08.1 | CHANGELOG: new entry for the fix, the assertion and the LNA change; one correction clause on the 2026-10-05 entry | 10 | both entries read correctly |
| T08.2 | `docs/agents/desktop.md` bullet: fixed in tree at `<rev>`, deployed at `<generation>` | 6 | bullet no longer says "INERT" without the fix |
| T08.3 | `FEATURES.md` KeePassXC row back to ✅ with the corrected note | 4 | row reads ✅ |
| T08.4 | `AGENTS.md` bullet: state and evidence pointer updated | 4 | bullet cites the fix commit |
| T08.5 | `docs/DOMAIN_LANGUAGE.md`: term "Managed extension policy" (3rdparty, no wrapper, replaces local settings) | 6 | term present |
| T08.6 | Annotation on the 2026-10-05 status report (§b.1, §b.3) pointing to the fix; never a rewrite | 6 | annotation present |
| T08.7 | `scripts/check-todo-system.sh` | 6 | rc=0; 0 drift lines for these rows |
| T09.1 | Owner answers D4 (default a) | 5 | answer recorded in the task |
| T09.2 | Read the home-manager `programs.keepassxc` module for the settings shape | 6 | nested-vs-dotted shape written down |
| T09.3 | Declare in `platforms/common/programs/keepassxc.nix`: `Security.LockDatabaseIdle`, the idle seconds when D4 = b, `Security.LockDatabaseScreenLock = true`, `Browser.UnlockDatabase = true` | 8 | parse in the same batch |
| T09.4 | Worktree eval of the rendered ini source | 12 | the declared keys are present |
| T09.5 | Pathspec commit | 5 | `git show --stat HEAD` lists one file |
| T10.1 | Read the `systemd.user.services` block in `niri-wrapped.nix` (about 830-915) and the session-manager single-instance list | 6 | both read |
| T10.2 | Add the `keepassxc` user unit (After and PartOf `graphical-session.target`, `ExecStart`, `Install.WantedBy`) | 8 | parse in the same batch |
| T10.3 | Check the stray-unit audit list for the new unit name | 6 | unit allowed or listed |
| T10.4 | Worktree eval of the unit | 8 | `systemd.user.services.keepassxc` renders |
| T10.5 | Pathspec commit | 4 | one file |
| T10.6 | After deploy: exactly one KeePassXC after login; the restore spawns no second one | 4 | one main process, read with `pgrep -cf '^/nix/store/[^ ]*/bin/keepassxc( \|$)'` (not `pgrep -x`: the wrapper's `comm` is `.keepassxc-wrap`) |
| T10.7 | 2026-12-15: the unit of T10.2 started KeePassXC bare and without a database and hit the start limit on 2026-12-11. `pkgs/wayland-wait-gate.nix` now holds the start until a compositor listens; `ExecStart` is one line, the gate, KeePassXC and the database path (`~/Documents/KeePassXC/MyAllKey's.kdbx`, directory 700, file 600). 2026-12-16: the unit shipped on 2026-12-15 with `ExecStart` as an argument list, home-manager rendered three `ExecStart=` lines and systemd refused it (`bad-setting`; KeePassXC down from 22:14 to 04:26, then a transient unit by hand). The unit is one string now, pinned by four assertions on the rendered lines; `systemd-shape-audit` class 12 fails every unit that renders several lines; a SigNoz rule alerts on the vault gauges; in tree, deploy pending (the box has been in an IO storm since 02:00); legs `keepassxcunit`, `waylandgate` and `shapeaudit` | 90 | selftest 10 of 10 in the build sandbox; six-case eval probe green; six legs PASS; `ccc681c33`; 2026-12-16: the derivation behind the unit file, realised by hand, carries one `ExecStart=` line and passes `systemd-analyze verify`; `keepassxcunit` 4 of 4, `shapeaudit` 6 of 6 |
| T10.8 | After deploy of the one-line unit: the process's command line names the database; `system_keepassxc_running` is 1 during a graphical session; `LoadState=loaded`. 2026-12-16: still open, the deployed unit stays invalid until the fix deploys; meanwhile KeePassXC runs through the transient unit `keepassxc-manual.service` (since 04:26, command line names the database, gauge 1) | 6 | `pgrep -cf '^/nix/store/[^ ]*/bin/keepassxc( \|$)'` → 1 |
| T11.1 | Owner answers D5 (default yes) | 4 | answer recorded |
| T11.2 | `modules/nixos/desktop/keepassxc-quick-unlock.nix`: a `runCommand` package carrying the policy file, added to `environment.systemPackages`; file and reference in ONE batch | 12 | `nix-import-lint` clean; parse in the same batch |
| T11.3 | Worktree eval: `config.environment.systemPackages` contains it | 8 | package present |
| T11.4 | After deploy: `pkaction --action-id org.keepassxc.KeePassXC.unlockDatabase` | 6 | action prints |
| T11.5 | 2026-12-15: the action was unknown for a day after its 2026-12-08 deploy, because the running polkitd never re-read its action directory and nothing reloaded it. `systemd.services.polkit` gets `reloadIfChanged = true`, no `reloadTriggers` (nixpkgs warns on the pair, and a reload trigger never fires in a switch that also changed the system path: switch-to-configuration-ng reloads only a unit carrying `X-ReloadIfChanged`), and the rules file and the policy file as `restartTriggers` entries; four assertions in `keepassxc-quick-unlock.nix`; legs `polkitreload` | 60 | probe green with no nixpkgs warning; three legs PASS; `ccc681c33` |
| T11.6 | LIVE since the 2026-12-15 22:14 deploy (read 2026-12-16 03:25): polkitd's PID 2019 is unchanged since 2026-12-12 22:03:30, `NRestarts=0`; the journal carries `Reloading Authorization Manager` at 22:14:49, 22:49:55 and 23:13:20, one per switch; `pkaction` prints the action | 6 | three reads, all three done |
| T12.1 | Read the tripwire block (`system-health.nix:2052-2075`) and its Gatus check (`gatus-config.nix:1363-1379`) | 8 | both read |
| T12.2 | Collector lines: `system_helium_passkey_policy_ok`, `system_keepassxc_running`, `system_keepassxc_proxy_alive` | 12 | derivation builds |
| T12.3 | Gatus check "Helium Passkey Policy": body pattern on the policy line only | 10 | check renders; no condition on the vault lines |
| T12.4 | Update the Gatus endpoint count wherever `doc-counts.nix` or docs pin it | 8 | counts agree |
| T12.5 | Build the collector derivation first (optional shellcheck checks apply) | 12 | build green |
| T12.6 | After deploy: textfile and Gatus | 10 | three lines present; check green |
| T13.1 | Load the `verify-before-filing` and `github-voice` skills | 6 | both loaded |
| T13.2 | Verify the premise at upstream HEAD: `passkeysGet` and `passkeysRegister` still pass no `triggerUnlock` | 8 | cited lines at HEAD |
| T13.3 | Draft the issue text (problem, evidence, proposed one-line change) | 10 | draft in the plan appendix or `docs/upstream-drafts/` |
| T13.4 | Owner files it | 6 | link recorded on the row |
| T14.1 | Owner registers a second Pocket ID passkey on a hardware key or the phone | 12 | two authenticators on the identity |
| T14.2 | Owner decides on importing other passkeys into KeePassXC | 8 | decision recorded |
| T14.3 | Agent ticks or annotates the two decision rows on all surfaces | 10 | rows agree |
| T15.1 | `lib/extension-ids.nix` with the id, and the three import sites, in one batch | 12 | `nix-import-lint` clean |
| T15.2 | Worktree eval; rendered policy byte-identical to before | 12 | `diff` empty |
| T15.3 | Pathspec commit; tick the row on both surfaces | 12 | `git show --stat HEAD` |
| T16.1 | Remove `ExtensionManifestV2Availability` and its comment (`browser-policies.nix:136-138`); macOS untouched | 8 | one hunk |
| T16.2 | Worktree eval: rendered JSON lacks the key | 10 | key absent |
| T16.3 | After deploy: `chrome://policy` in a throwaway profile | 6 | row gone |
| T16.4 | CHANGELOG line and pathspec commit | 6 | commit present |
| T17.1 | Re-confirm at the deployed Chromium tag that the feature does not exist (done for 158.0.8127.88 on 2026-12-06) | 6 | 0 hits |
| T17.2 | Remove the flag from `base.nix:85` and rewrite the comment | 8 | one hunk |
| T17.3 | Build the wrapper derivation first | 10 | build green |
| T17.4 | After deploy: running cmdline lacks the flag; hybrid still `true` in the capability probe | 6 | both hold |
| T18.1 | Confirm from Helium's packaging which policy directory it reads | 12 | source cited |
| T18.2 | Drop the `helium/policies` emission and comments, or document why it stays | 12 | one hunk or one paragraph |
| T18.3 | Eval and pathspec commit | 6 | commit present |
| T19.1 | Owner decides on macOS parity | 10 | decision recorded |
| T19.2 | If yes: read the macOS loader shape (`LoadPolicyForDomain` in `policy_loader_common.cc`), then mirror the policy in `platforms/darwin/programs/chrome.nix` | 12 | shape verified before the edit |
| T19.3 | Tick or annotate the row on all surfaces | 8 | rows agree |
| T20.1 | Tick or annotate every row this plan touched on both surfaces | 12 | rows agree |
| T20.2 | Status report with its own harvest | 12 | report in `docs/status/` |
| T20.3 | `scripts/plan-marker.sh <this file> done <instance>` | 4 | marker reads EXECUTED |
| T20.4 | `scripts/check-todo-system.sh` and the docs-gates battery on the new report | 12 | rc=0; findings routed |
| T20.5 | Final push; `git status -sb` in sync | 8 | no ahead marker |

Sums: 36 + 54 + 60 + 30 + 30 + 42 + 48 + 42 + 36 + 36 + 30 + 60 + 30 + 30 + 36 + 30 + 30 + 30 + 30 + 48 = 768 minutes.

## 7. Execution graph

```mermaid
flowchart LR
  O7{{"O7: plan approval"}} --> T01
  O1{{"O1: vault posture (D4)"}} --> T09
  O2{{"O2: Quick Unlock (D5)"}} --> T11
  O3{{"O3: file upstream?"}} --> T13
  O4{{"O4: second authenticator + import"}} --> T14
  O5{{"O5: macOS parity?"}} --> T19

  subgraph Tier1["Tier 1: the feature works, 3.0 h, 50 points"]
    direction LR
    T01["T01 fix + assertion<br/>36m"] --> T02["T02 negative legs<br/>54m"] --> T03["T03 commit, deploy, live proof<br/>60m"] --> T04["T04 owner ceremony<br/>30m"]
  end

  subgraph Tier2["Tier 2: same pipeline and truth, 2.7 h, 24 points"]
    direction LR
    T05["T05 LNA format<br/>30m"] --> T06["T06 LNA leg + live<br/>42m"]
    T07["T07 render pin<br/>48m"]
    T08["T08 docs truth pass<br/>42m"]
  end

  subgraph Tier3["Tier 3: vault, observability, upstream, 3.7 h, 24 points"]
    direction LR
    T09["T09 vault settings<br/>36m"] --> T10["T10 autostart<br/>36m"]
    T11["T11 polkit action<br/>30m"]
    T12["T12 chain observable<br/>60m"]
    T13["T13 upstream draft<br/>30m"]
    T14["T14 second authenticator<br/>30m"]
  end

  subgraph Tier4["Tier 4: cleanup and close, 3.4 h, 2 points"]
    direction LR
    T15["T15 extension id<br/>36m"]
    T16["T16 MV2 policy<br/>30m"]
    T17["T17 hybrid flag<br/>30m"]
    T18["T18 policy dir twin<br/>30m"]
    T19["T19 macOS<br/>30m"]
    T20["T20 close-out<br/>48m"]
  end

  T02 --> T05
  T02 --> T07
  T03 --> T08
  T03 --> T12
  T03 --> T15
  T03 --> T16
  T03 --> T17
  T03 --> T18
  T08 --> T20
  T12 --> T20
  T20 --> END(["pushed, marker EXECUTED"])
```

Tier 1 is one chain. T05 (the LNA fix) can run in parallel with T03 once T02 has landed; T12 and the cleanup tail wait for the deploy so that one switch carries them.

## 8. Owner gates

| Gate | Question | Default the plan assumes | Blocked tasks |
| --- | --- | --- | --- |
| O7 | May execution start? | nothing runs before this answer | all |
| O1 | Vault posture: autostart with no idle lock (a), longer lock with autostart (b), or today's manual start (c) | (a) | T09, T10 |
| O2 | Register Quick Unlock's polkit action (desktop password can unlock the vault through its button)? | yes | T11 |
| O3 | File the `triggerUnlock` change upstream? | draft only | T13.4 |
| O4 | Register a second Pocket ID authenticator; import other passkeys? | second authenticator yes, import undecided | T14 |
| O5 | macOS passkey parity? | undecided | T19 |
| O6 | The ceremony itself (T04.1 to T04.4) | owner hands | T04 |

**Answers recorded 2026-12-08 (owner, through the session's question form):** O1 = **(a)** autostart at login, no idle lock (T09 and T10; the MacBook keeps KeePassXC's 15-minute idle lock because it gets no autostart). O2 = **yes** (T11 registers only the policy file KeePassXC already ships; the application stays home-manager's). O3 = **open**: the owner asked to see the comment first; the draft from section 13 was shown in the session and the decision is pending (T13.4). O4 = **open**, owner hands (T14). O5 = **yes** (T19 stages the policy as a managed-preference plist; its effect can only be proven on the Mac). O6 = **not tried yet** (T04 stays open).

## 9. Guardrails

1. **Fix and assertion land in one batch.** An assertion without the fixed shape fails every evo-x2 eval in the shared tree (fleet-wide, every session). Same for the LNA assertion.
2. **Eval-forced files are edited in a detached worktree** (`git worktree add --detach ~/.cache/helium-passkeys/wt HEAD`), with `nix-instantiate --parse` in the same tool batch as the edit; proofs run there, then port with one `git apply` and re-prove once at a quiescent moment.
3. **Never the main profile.** Every browser probe uses `--user-data-dir` under `~/.cache/helium-passkeys/`; leftovers are killed by explicit PID; the profile is trashed after.
4. **Deploy lane:** `scripts/deploy-when-quiescent.sh --fire` only; a refusal ends the task, never a retry loop.
5. **Shared tree:** pathspec commits; read `git log -1` before any amend; never amend a commit that is not HEAD or holds foreign files.
6. **Queue intake:** the session's cap of 3 new queue rows is spent. T16, T17 and T18 are recorded in section 11 for the next session to mint; everything else has a row.
7. **No upstream pushes, no secret values on command lines, `trash` not `rm`.**

## 10. Rollback

| Change | Revert |
| --- | --- |
| Policy shape and assertion (T01, T02) | `git revert` of the commit; the wrapper shape is inert again, which is the state of the last two months |
| LNA format and assertion (T05, T06) | `git revert`; Chromium then reports the format error again |
| Render pin (T07) | remove the imports line in `flake.nix` |
| Vault settings (T09), autostart (T10), polkit package (T11) | each is one file; `git revert` and the next switch restores the previous behavior |
| Collector and Gatus check (T12) | `git revert`; Gatus drops the check at the next provision |
| Cleanup tail (T15 to T18) | each is its own commit |

## 11. Errata and backlog

| Item | Correction |
| --- | --- |
| Pareto plan 2026-10-06, P21 "dp1/dp2 KeePassXC native-messaging manifests" | moot: the dp profiles were removed on 2026-10-06 |
| Pareto plan 2026-10-06, P21 "managed-storage key verify" | done 2026-12-06 (queue row ticked on both surfaces) |
| Pareto plan 2026-10-06, P21 "Eval-check pinning the 3rdparty passkey policy render (extendModules + negative)" | its wording would have pinned the inert shape; superseded by T02 and T07 |
| Status 2026-10-05 §b.2 and §g.2 (dp profiles) | moot since 2026-10-06 |
| Status 2026-10-05 "render-verified" (§a.4) | proved the file's text, not the effect; superseded by section 1 |
| Status 2026-12-06 07:52, LNA "corrected value not tested" | tested on 2026-12-06 19:5x: the CIDR form reads OK |

New tasks this plan surfaced that are NOT rowed (intake cap): T16 (dead MV2 policy), T17 (dead hybrid flag), T18 (second policy directory). Existing rows cover every other task.

Out of scope, rows exist elsewhere: the nsfw extension's disabled state in the live profile (`docs/todo/ai-stack.md`), the Chromium launch storm (unrowed), the decrypt-overlay verify battery (`docs/todo/services.md`).

## 12. Done bar for the whole plan

- A page in Helium gets the KeePassXC passkey override with the vault open, and the owner has logged into Pocket ID through it at least once (T01 to T04).
- Reintroducing the `policy` wrapper fails the evo-x2 eval with the assertion's message, proven by a negative leg (T02).
- `chrome://policy` on this host reads `settings` OK for KeePassXC-Browser and OK for `LocalNetworkAccessIpAddressSpaceOverrides`; `ExtensionManifestV2Availability` is gone (T03, T06, T16).
- `checks.x86_64-linux.browser-policy-guards` is green and fails on the wrapper (T07).
- CHANGELOG, `docs/agents/desktop.md`, `AGENTS.md`, FEATURES and the queue agree with the live state (T08, T20).
- Every owner gate has a recorded answer and its tasks are either done or closed with the answer (section 8).
- The plan marker reads EXECUTED and master is pushed (T20).

## 13. Appendix: upstream comment draft for keepassxreboot/keepassxc#10471 (T13.3, 2026-12-07)

State: draft only (owner gate O3, default "draft only"). The owner files it (T13.4); nothing was posted. Before posting, re-read the cited source lines at the two named commits. The comment text is the block between the four-backtick fences below.

DUPLICATE: keepassxreboot/keepassxc#10471 "Database unlock dialog does not open with Passkeys" (open, labels `feature: Browser` and `feature: Passkeys`, milestone v2.9.0) already tracks this, so what follows is drafted as a COMMENT on that issue, not as a new issue in keepassxreboot/keepassxc-browser. Two extension issues were closed with a pointer to it: keepassxc-browser#2554 (closed as duplicate, 2025-05-18) and keepassxc-browser#3174 (closed as not planned, 2026-11-17, same toast with KeePassXC 2.8.0 and extension 1.10.4.1).

Title, only if this is ever filed as a new issue in keepassxreboot/keepassxc-browser:
Passkey requests never set `triggerUnlock`, so a locked database gets no unlock prompt and the browser's own passkey UI takes over

Owner notes (not part of the comment):
- Passing `triggerUnlock` alone is not a fix. KeePassXC answers the unlocking request with an error immediately (cited below), which is what the maintainer described in the first comment of #10471 on 2024-03-19. The comment therefore proposes two steps and states what step 1 alone does.
- The repository names in the original brief do not exist: `keepassxc/keepassxc-browser` and `keepassxc/keepassxc` return 404. Both live under `keepassxreboot`, and the extension code sits in a `keepassxc-browser/` subdirectory, so the file is `keepassxc-browser/background/keepass.js`.
- Versions read locally on 2026-12-07: Helium 0.22.6.1 with Chromium 158.0.8127.107 is the running binary (`helium --version`, and the DevTools version line of a throwaway profile); a 0.22.7.1 source exists in the Nix store but no running browser showed it. KeePassXC 2.8.0, KeePassXC-Browser 1.10.4.1.
- No passkey ceremony was run in this session. Confirm the toast and the browser passkey dialog match your own observation before posting.
- To post: `gh issue comment 10471 --repo keepassxreboot/keepassxc --body-file docs/drafts/2026-12-07_keepassxc-10471-trigger-unlock-comment.md` (that file is the text between the four-backtick fences below, extracted verbatim on 2026-12-09). Re-read the cited lines at the two commits first. Nothing has been filed.

Comment for https://github.com/keepassxreboot/keepassxc/issues/10471 (standalone copy, the postable file: `docs/drafts/2026-12-07_keepassxc-10471-trigger-unlock-comment.md`):

````markdown
> Some kind of special handling is needed for this.

@varjolintu Here is that code path at the current commits. The first half is two lines in the extension, the second half is the special handling.

Setup: KeePassXC 2.8.0, KeePassXC-Browser 1.10.4.1, Helium 0.22.6.1 (Chromium fork, 158.0.8127.107), Linux.

**What the extension sends today** (keepassxreboot/keepassxc-browser at `develop` 25809b53d86bdd4d99a4b01e42032499d321b98b, 2026-12-05). Both passkey functions call the association test without the flag (`keepassxc-browser/background/keepass.js`):

```js
// background/keepass.js:624  keepass.passkeysRegister, line 626
const taResponse = await keepass.testAssociation(tab, [ false ]);
// background/keepass.js:660  keepass.passkeysGet, line 662
const taResponse = await keepass.testAssociation(tab, [ false ]);
```

`testAssociation` takes `[ enableTimeout = false, triggerUnlock = false ]` (lines 271-272) and passes both to `getDatabaseHash`, which forwards `triggerUnlock` to `keepassClient.buildRequest` (lines 337 and 354-360). `buildRequest` only sets the field when it is true (`background/client.js:243-245`):

```js
if (triggerUnlock) {
    request.triggerUnlock = 'true';
}
```

The precedent in the same file is `keepass.retrieveCredentials` (`get-logins`), lines 126-127:

```js
const [ url, submiturl, triggerUnlock = false, httpAuth = false ] = args;
const taResponse = await keepass.testAssociation(tab, [ false, triggerUnlock ]);
```

`keepass.associate` sets the flag on its own message (line 248). `passkeysGet`, `passkeysRegister`, `getTotp` (line 574), `getDatabaseGroups` (line 492) and `createNewGroup` (line 532) pass `[ false ]`.

**What KeePassXC does while the database is locked** (2.8.0, commit 1c2f23ef5914c0f442a00533def1689857afb5a7; lines 64-71 are unchanged on `develop` 2bc4c186808a877226d3ec5bc1ed247d0dccc70e):

```cpp
// src/browser/BrowserAction.cpp:53-57
bool triggerUnlock = false;
const auto trigger = json.value("triggerUnlock").toString();
if (!trigger.isEmpty() && trigger.compare(TRUE_STR) == 0) {
    triggerUnlock = true;
}

// src/browser/BrowserAction.cpp:64-71
if (action.compare(BROWSER_REQUEST_CHANGE_PUBLIC_KEYS) != 0 && action.compare(BROWSER_REQUEST_REQUEST_AUTOTYPE) != 0
    && !browserService()->isDatabaseOpened()) {
    if (m_clientPublicKey.isEmpty()) {
        return getErrorReply(action, ERROR_KEEPASS_CLIENT_PUBLIC_KEY_NOT_RECEIVED);
    } else if (!browserService()->openDatabase(triggerUnlock)) {
        return getErrorReply(action, ERROR_KEEPASS_DATABASE_NOT_OPENED);
    }
}
```

`openDatabase` only emits the unlock request and still returns false for a locked database (`src/browser/BrowserService.cpp:121-138`, quote from lines 131-137; line 123 returns false without any prompt when the browser setting `Browser/UnlockDatabase` is off, default on at `src/core/Config.cpp:173`):

```cpp
if (triggerUnlock && !m_bringToFrontRequested) {
    m_bringToFrontRequested = true;
    updateWindowState();
    emit requestUnlock();
}

return false;
```

So the request that triggers the unlock dialog is answered with `ERROR_KEEPASS_DATABASE_NOT_OPENED` right away. On the extension side `getDatabaseHash` then sets `keepass.isDatabaseClosed = true` (lines 390-394 and 400-409), `testAssociation` returns false (line 277), and `passkeysGet` and `passkeysRegister` return `null` (lines 663-666 and 627-630).

**What the page sees then** (`content/passkeys-inject.js`, byte-identical between tag 1.10.4.1 and `develop` 25809b5):

```js
// lines 71-72
// `null` - Any error not related to passkeys (no connection to KPXC, database not opened, unknown error, etc.)
const errorCode = ret === null ? PASSKEYS_REQUEST_CANCELED : ret?.response?.errorCode;
```

The toast says "Passkeys request canceled." (notification at line 80, code 22) although nothing was canceled. `sendPasskeysResponse` adds `fallback: kpxcPasskeysUtils?.passkeysFallback` (`content/passkeys-utils.js:43-47`), and with the default `passkeysFallback: true` (`background/page.js:33`) `content/passkeys.js` calls the browser's original `navigator.credentials.get` (lines 304-310, `create` at 280-286). With the default idle lock of 900 s (`src/core/Config.cpp:151-152`) that is the normal state after a break. keepassxc-browser#3174 reports this exact toast with 2.8.0 and 1.10.4.1.

**Proposed change**, extension side:
1. `keepass.passkeysRegister` (line 626) and `keepass.passkeysGet` (line 662) call `keepass.testAssociation(tab, [ false, true ])`, same as `retrieveCredentials`. The `get-databasehash` request then carries `triggerUnlock: 'true'` and KeePassXC raises its window and emits `requestUnlock()`.
2. Because KeePassXC still answers that request with the error, both functions then wait for the unlock before sending `passkeys-get` or `passkeys-register`. KeePassXC broadcasts `database-unlocked` on unlock (`src/browser/BrowserService.cpp:1738-1750`) and the background script already receives it (`background/client.js:424-429`, which calls `keepass.updateDatabase`). One way: re-run the association test when that message arrives, bounded by the lifetime timer the content script starts with `publicKey.timeout` (`content/passkeys-inject.js:65`), and return `null` on cancel or timeout so the existing fallback logic applies.
3. Report the locked case as `kpErrors.DATABASE_NOT_OPENED` (`background/client.js:14`) instead of code 22, so the toast names the real state.

**Expected behavior**: with step 1 only, the KeePassXC unlock dialog opens and the browser's own passkey dialog opens next to it, because the passkey request was already answered. That is the situation described in the first comment of this issue. With steps 1 and 2: unlock dialog, after unlock the passkey selection, then the assertion. On cancel or timeout the request ends the way a canceled request ends today.

**Not tested**: I did not run a passkey ceremony against a locked database while writing this. Everything above is read from the sources at the named commits, plus byte comparisons of the installed 1.10.4.1 files against tag 1.10.4.1 and `develop` 25809b5 (installed `keepass.js` differs from `develop` in one unrelated line, `MAX_RELATED_ORIGIN_LABELS` at line 30; `background/page.js` differs too, its line is cited at `develop`). Step 2 is a design sketch, nothing is implemented. Assembled with Crush from the sources at the commits named above.
````
