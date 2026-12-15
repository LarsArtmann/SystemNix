> **Corrected 2026-12-15 (`ccc681c33`).** Three claims of this wave did not hold. (1) The `keepassxc` user unit it shipped started KeePassXC bare and without a database: it aborted with a core dump whenever niri was not listening and hit the start limit on 2026-12-11; since 2026-12-15 the unit starts through `pkgs/wayland-wait-gate.nix` with the database path. (2) The Quick Unlock action was unknown after a switch because the running polkitd never re-read its action directory and nothing reloaded it: switch-to-configuration-ng reloads a changed unit only with `X-ReloadIfChanged`, and a `reloadTriggers` entry never fires in a switch that also changed the system path; since 2026-12-15 polkit has `reloadIfChanged = true`, no `reloadTriggers` (nixpkgs warns on the pair), and the rules and policy files as `restartTriggers` entries. (3) The gauges `system_keepassxc_running` and `system_keepassxc_proxy_alive` could never read 1, because `pgrep -x keepassxc` does not match the wrapper's `comm` name `.keepassxc-wrap`; they match the command line since 2026-12-15. Evidence and lessons: `docs/status/2026-12-15_07-27_helium-passkeys-gate-selftest-10-of-10-in-sandbox-polkit-fix-redesigned-to-reload-if-changed-nothing-in-master-probe-evals-still-red-live-state-moved-since-12-12-status-self-review.md` and the 2026-12-15 close-out report beside it; `docs/agents/desktop.md` "GUI user units start through the Wayland gate"; `docs/agents/systemd.md` "polkit reads a new action only after a reload".

**Scope line.** This report covers ONE manager session and its follow-up read: the execution of the approved plan `docs/planning/2026-12-06_20-22_SUPERB-helium-passkeys-policy-fix-vault-reachability-and-regression-pins.md` from its resume at 12:06 on 2026-12-07 to the close of the last worker round at 23:43 on 2026-12-07, plus a read-only re-verification this morning (11:17 to 11:30 on 2026-12-08). It continues the two earlier snapshots of the same plan: [status 2026-12-07 11:30](./2026-12-07_11-30_helium-passkeys-plan-executed-fix-in-tree-not-deployed-guards-green-second-wave-in-worktrees-subagent-pools-limited-status-self-review.md) and [status 2026-12-07 23:10](./2026-12-07_23-10_helium-passkeys-second-wave-ported-live-gen-1042-chrome-policy-ok-rows-docs-flipped-owner-gates-open-status-self-review.md). The session ran as a manager that dispatched Z.ai subagents (one file or one measurement per prompt) and ran single commands itself. `git rev-parse --short HEAD` = `1e744481b` (run at 11:17 on 2026-12-08; tree clean; `master...origin/master` in sync).

**Verified, with the command or artifact (fresh reads this morning unless a time is given):**

| Claim | How it was verified |
| --- | --- |
| The fix is live and still live: generation `system-1042`, same boot as yesterday | `readlink /run/current-system` = `/nix/store/crpx57rywykchxld3fy2pkc4bhcs86lq-nixos-system-evo-x2-…`; newest profile link `system-1042-link`; boot id `9d597963`, uptime 5 days 20 h; no deploy log newer than `2026-12-07_21-17-44` in `/var/log/systemnix-deploys/` |
| The KeePassXC-Browser passkey policy is rendered without the `policy` wrapper | `env jq -c '.["3rdparty"].extensions.oboonakemofpalcgghocfoadofidjkkk' /etc/chromium/policies/managed/extra.json` gives `{"settings":{"passkeys":true,"passkeysFallback":true}}` (11:19 today; same at 21:54 yesterday) |
| The dead MV2 policy is gone | `env jq 'has("ExtensionManifestV2Availability")' /etc/chromium/policies/managed/extra.json` gives `false` |
| The Local Network Access override is in the CIDR form and the `/etc/helium` twin is gone | `/etc/chromium/policies/managed/dnsblockd-lna.json` is `{"LocalNetworkAccessIpAddressSpaceOverrides":["192.168.1.200/32=public"]}`; `/etc/helium/policies/managed/dnsblockd-lna.json` does not exist |
| Chromium accepts both policies (the plan's `chrome://policy` bar) | throwaway-profile probes yesterday on `system-1042`, browser line `Chrome/158.0.8127.107`: 21:54:45 `LocalNetworkAccessIpAddressSpaceOverrides=["192.168.1.200/32=public"] [Platform,Machine,Mandatory,OK,Value]` and no `ExtensionManifestV2Availability` row; 21:55:12 `KeePassXC-Browser \| oboonakemofpalcgghocfoadofidjkkk \| settings \| {"passkeys":true,"passkeysFallback":true} \| Platform \| Machine \| Mandatory \| OK \| Value`. BEFORE, on `system-1041` at 15:35: the LNA row read `Error` (`Value doesn't match format.`), the MV2 row `Unknown policy.`, and there was no KeePassXC row |
| The chain is observable | `/var/lib/prometheus-node-exporter/textfile_collectors/system_health.prom` (written 11:13:34 today) carries `system_helium_passkey_policy_ok 1`, `system_keepassxc_running 0`, `system_keepassxc_proxy_alive 0` |
| The Gatus check is loaded and silent | `gatus.service` was stopped and started by the switch (deploy log lines 589 and 612), the process started 21:52:27 yesterday; `journalctl --since "2026-12-07 21:52:00" -t gatus` holds 326 lines at 11:19 today, 0 name the check, 153 carry an initial alert for 24 other endpoints |
| The deploy that carried the wave | `/var/log/systemnix-deploys/2026-12-07_21-17-44.log`: battery `149 passed, 14 warnings, 0 failed`, `✓ Boot-entry anchored`, `deploy exited code=0 at 2026-12-07 22:28:11 after 4227s`; started 21:17:44 from HEAD `88d8c63e3`; its line 13 reads `DEPLOY_FORCE_PRESSURE=2 set`. The session behind it is another one's |
| The wave and its proofs | `git show --stat e5b9e79a7` (14 files of the wave); frozen-worktree evals at the wave commit: evo-x2, darwin and rpi3-dns toplevel `drvPath` all rc=0 (yesterday, listed in the 23:10 report); `browser-policy-guards` green and red on a re-added twin; `doc-counts` green with the Gatus count 335 |
| Rows agree on both surfaces | fresh counts today: queue has the three live rows as `- [x] [blocked:deploy]` (policy shape, chain observable, LNA format) and the eval-check pin and extension-id rows as `[x]`; `docs/todo/desktop.md` has its two and `docs/todo/services.md` its one; the ceremony row is open (`- [ ] [blocked:user]`) on both. `bash scripts/check-todo-system.sh` at 11:2x today: rc=0, `OK: TODO queue/library structure clean`, WARN 143 unharvested §f reports fleet-wide, none about these rows |
| Docs state the live truth | CHANGELOG entry (title "deployed 21:51 as generation `system-1042`", correction clause on the 2026-10-05 entry), `docs/agents/desktop.md` bullet, `AGENTS.md` bullet, FEATURES row (still 🟡), `docs/DOMAIN_LANGUAGE.md` term and count, two annotations on the 2026-10-05 report; workers' `rg -c 'NOT deployed at writing'` returned 0 for each file yesterday |
| Tree-wide Nix lints on `1e744481b` | `nix build --no-link '.#checks.x86_64-linux.statix'` rc=0 and `.#checks.x86_64-linux.deadnix` rc=0 (11:28 today); `.#checks.x86_64-linux.nix-import-lint` FAILS with 2 findings, both in `platforms/nixos/rpi3/default.nix` (lines 346 and 351 reference `platforms/nixos/secrets/netbird-rpi3.yaml`, which is not in the tree); none of this wave's files has a finding |
| Master is pushed and the pushed range is secret-clean | `git status -sb` gives `## master...origin/master`; the reflog shows `origin/master` "update by push" at 2026-12-08 11:23:21 (not run by this session); `gitleaks detect --source . --log-opts="HEAD~43..HEAD"`: 43 commits scanned, no leaks found |
| Session hygiene | `git worktree list` shows no worktree under `~/.cache/helium-passkeys/` (all ten removed yesterday); no deploy waiter armed by this session |

**NOT verified here, and why:**

- What the extension itself reads from `chrome.storage.managed` on the live generation. The probe found the KeePassXC-Browser service worker but its evaluate call failed (`'Runtime.evaluate' wasn't found`); `chrome://policy` reads the policy OK and the 2026-12-06 A/B showed the extension reading the wrapper-free shape.
- The Gatus verdict of the new check. Its status API answers `401 token is missing or invalid` on loopback and through the vHost; the journal evidence is an absence of alerts, not a green read.
- `chrome://policy` in the owner's main profile and the first Pocket ID login through the KeePassXC dialog. Only throwaway profiles were probed; the ceremony is the owner's.
- The command line of the owner's running Helium. The deployed wrapper has no `WebAuthenticationHybridTransport` flag, but at 11:19 today no process matched `helium --ozone-platform-hint`, so there was no running instance to read.
- The activation that carried the wave ended with exit 4 and 12 smoke failures (the deploying session's [report, 22:39](./2026-12-07_22-39_deploy-unblocked-gen-1042-landed-exit-4-three-failed-units-12-smoke-fail-services-down-io-storm-status-self-review.md)). The services it lists as down (monitor365-server, llama-chat, bank-sync, inboxclean-web, pim-sync) are not files this wave touched; I did not examine the failed units beyond that list, and I did not re-check those services this morning.
- Whether `checks.x86_64-linux.dns-blocker-render` is still red. It was red by design yesterday (ten gateway legs); nothing in the tree changed since HEAD `1e744481b`.
- `scripts/session-start-probe.sh` and the CI run list were not re-run today (yesterday 12:06: 3 of 8 workflows green).
- Subagent edits were verified through their own commands and their 5-line reports, not by a second run of each command.

**Related:** the plan above (section 13 holds the upstream comment draft; its tombstone line carries the state); the evidence report [status 2026-12-06 07:52](./2026-12-06_07-52_helium-passkeys-policy-inert-3rdparty-policy-wrapper-root-caused-ab-proven-keepassxc-chain-gaps-status-self-review.md); the annotated original [status 2026-10-05 13:51](./2026-10-05_13-51_helium-passkeys-keepassxc-session-and-self-review.md).

---

## Verdict

Every task of this plan that an agent can do is done, live and documented. The KeePassXC passkey policy works for the first time since it was written on 2026-10-05: generation 1042 renders it in the shape Chromium 158 accepts, and Chromium's own policy page reads it OK. The Local Network Access override reads OK too, three dead artifacts are gone, and the regression class is pinned three ways (an eval-time assertion with negative legs, a green flake check, a live metric behind a Gatus check). Rows and docs on every surface say what is true. What remains is the owner's part: one login through the KeePassXC dialog to confirm the effect in the main profile, and six decisions (O1 to O6).

## a) FULLY DONE

| # | Item | Evidence | Scope |
| - | --- | --- | --- |
| 1 | T01 policy shape fix plus eval-time `browser-policy-shape` assertion | commit `41868151b`; live `extra.json` read above | `platforms/nixos/system/configuration.nix`, `modules/nixos/desktop/browser-policies.nix` |
| 2 | T02 negative legs (`passkeypolicy`) | commit `bd76cdef6`; 2 PASS in the harness run (11:30 report) | `scripts/negative-test-lints.sh` |
| 3 | T03 deploy and live proof (file reads, throwaway-profile `chrome://policy` BEFORE and AFTER) | generation `system-1042`, deploy log `2026-12-07_21-17-44` exit 0; probes 15:35 / 21:54 / 21:55 | evo-x2 |
| 4 | T05 and T06 Local Network Access CIDR form, `dnsblockd-lna-shape` assertion, negative legs (`lnaformat`), live read | commits `41868151b`, `bd76cdef6`; live LNA file and `chrome://policy` OK | `platforms/nixos/system/dns-blocker-config.nix`, `modules/nixos/services/dnsblockd-cert-trust.nix` |
| 5 | T07 render pin check `browser-policy-guards`, with a leg for the dead policy twin (beyond the plan) | `e5b9e79a7`; green and red builds (23:10 report) | `flake/parts/checks/browser-policy-guards.nix`, one import line in `flake.nix` |
| 6 | T12 chain observability: three textfile lines and the Gatus check "Helium Passkey Policy" | `e5b9e79a7`; textfile lines live; Gatus restarted with the check, no alert | `modules/nixos/services/system-health.nix`, `gatus-config.nix`, README and `docs/DOMAIN_LANGUAGE.md` count 335 |
| 7 | T15 extension id single-sourced | `e5b9e79a7` | `lib/extension-ids.nix`, `lib/default.nix`, three consumer sites |
| 8 | T16 dead MV2 policy dropped | live file lacks the key; no `chrome://policy` row | `modules/nixos/desktop/browser-policies.nix` |
| 9 | T17 dead hybrid flag dropped | deployed wrapper `/nix/store/z73z56ak45snfc67f3fhxlky7hwawj6f-helium/bin/helium` has 0 occurrences | `platforms/common/packages/base.nix` |
| 10 | T18 dead `/etc/helium` policy twin dropped and pinned | file gone on `system-1042`; `browser-policy-guards` red on its return | `modules/nixos/services/dnsblockd-cert-trust.nix`, `tests/test-dns-blocker-render.nix` |
| 11 | T08 docs truth pass, flipped to the live state | CHANGELOG, `docs/agents/desktop.md`, `AGENTS.md`, FEATURES, `docs/DOMAIN_LANGUAGE.md`, annotations on the 2026-10-05 report; daemon commits `7bfff131e`, `da1f95589`, `308f06fe7`, `e12ecc03a`, `d590cc11c` and the flip round | docs |
| 12 | T13.3 upstream draft kept durably, version line corrected to the running binary | plan section 13, commit `93444419f` | the plan file |
| 13 | T20.1 rows on both surfaces: ticked, retagged, ticked again after the live reads, annotated | gate rc=0 today | `TODO_LIST.md`, `docs/todo/desktop.md`, `docs/todo/services.md`, `docs/todo/upstream.md` |
| 14 | T20.4 gate | `bash scripts/check-todo-system.sh` rc=0 (yesterday 20:19 and today 11:2x) | repo gate |
| 15 | T20.5 push | master in sync; the push at 11:23:21 today was not run by this session; gitleaks on the 43 commits: no leaks | origin |

## b) PARTIALLY DONE

| # | Item | What works | What remains | Blocker | Effort |
| - | --- | --- | --- | --- | --- |
| 1 | T03.5 extension-side read | `chrome://policy` reads the KeePassXC `settings` policy OK | a direct `chrome.storage.managed.get(null)` inside the extension on generation 1042 | the probe script's evaluate call fails on the service-worker target | S |
| 2 | T12.6 Gatus green | the check is loaded; 0 of 326 journal lines name it | the check's own verdict | the status API needs a token this session has no path for | S |
| 3 | T17.4 running command line | the deployed wrapper lacks the flag | read the command line of a Helium started after 21:51 yesterday | the owner's browser: no instance was running at 11:19 today | S |
| 4 | T20.3 plan marker | the tombstone line carries the live state | EXECUTED | needs the owner gates answered or closed | S |
| 5 | T04 owner ceremony | the policy is live and reads OK on a throwaway profile | `chrome://policy` in the main profile, one Pocket ID login through the KeePassXC dialog, a second passkey registered into the vault | owner hands (gate O6) | S |
| 6 | T20.5 push by this session | master is in sync and secret-clean | nothing; recorded here because this session did not perform the push | none | done |

## c) NOT STARTED (all behind an owner gate; no line written by design)

| Task | What is planned | Why not started | Default the plan assumes |
| --- | --- | --- | --- |
| T09 | KeePassXC lock settings declared in `programs.keepassxc.settings` | gate O1 (vault posture) unanswered; the plan says "not applied without an answer" | (a) autostart, no idle lock |
| T10 | a `keepassxc` user unit started at login | depends on T09 | part of (a) |
| T11 | a package that registers Quick Unlock's polkit action | gate O2 unanswered (a security posture choice) | yes |
| T13.4 | file the upstream comment on keepassxreboot/keepassxc#10471 | gate O3: the draft is ready in plan section 13; the owner files it | draft only |
| T14 | second Pocket ID authenticator; import of other passkeys | gate O4: owner hands | second authenticator yes, import undecided |
| T19 | macOS passkey parity | gate O5: undecided | undecided |

## d) TOTALLY FUCKED UP

**Mine**

| # | What | Severity | Root cause | Mitigation or state |
| --- | --- | --- | --- | --- |
| 1 | A new pin landed inside a fixture that is red on purpose. The render-test leg for the dropped twin sat in `tests/test-dns-blocker-render.nix`, whose build fails on ten gateway legs, so it enforced nothing | medium (a silent no-gate) | the plan named that file without knowing the fixture is red until the gateway ruling | the enforcing leg moved into the green `browser-policy-guards` check the same afternoon, with a red proof; the test leg stays for later |
| 2 | Queue and library drifted for about 38 minutes (15:45 to 16:23:57): the queue carried two ticks while its library rows were still open | medium (the pairing rule exists to stop exactly this) | the provider's 5-hour limit killed the library worker before its first edit while the queue worker had already finished | the library ticks landed at 16:23:57; gate rc=0 since |
| 3 | darwin and rpi3-dns were evaluated only at 21:17, seven hours after the wave reached master, although both platforms import files the wave changed | medium (a latent break of two other hosts) | the plan's proof steps named evo-x2 only | both green; the lesson is written under (e) |
| 4 | A note I dictated claimed the upstream row's "original text" named repositories that do not exist. It named none | low (a false statement in a queue file) | I wrote from memory of the research brief instead of reading the row | corrected in `88d8c63e3` |
| 5 | My first deploy waiter stopped on the wrong condition (four flock refusals between 18:36 and 18:43, while another session's deploy held the lock) and its two fire attempts left lines in that session's timeline | low | I classified only the guard-recency refusal as "wait again" | rewritten with calm checks; stopped by hand at 22:07 once generation 1042 was live, because a later fire would have switched the box back to an older commit |
| 6 | I ran proof evals and two check builds between 14:20 and 14:40 yesterday, inside a window in which the memory guard tripped at 14:06, 14:09, 14:13 and 14:45 | low (added load to a storm) | the proof sequence did not look at pressure first | none needed; the lesson is in (e) |
| 7 | The Gatus count was re-stamped four times in 90 minutes (332, 333, 334, 335) across two stale worktree bases, and `doc-counts` was red once for another session's FEATURES packages drift | low | a hot README line that does not name the revision it measured | green with 335 |
| 8 | About six of the session's nine hours went to waiting on the deploy lane | low for this plan, high for throughput | guard trips every 2.5 minutes during storms and io PSI of 40 percent with the disk 81 percent busy refused every gated attempt | nothing forced by this session |
| 9 | A worker removed its own scratch copy under `/tmp` with `rm -rf` instead of `trash` (outside the repo, no repo content) | none | a worker prompt that did not repeat the trash rule | noted |

**Noticed in passing, not mine, not diagnosed**

| # | What | Severity | What I know | What I did not do |
| --- | --- | --- | --- | --- |
| 10 | `checks.x86_64-linux.nix-import-lint` is red on `1e744481b`: `platforms/nixos/rpi3/default.nix` lines 346 and 351 reference `platforms/nixos/secrets/netbird-rpi3.yaml`, which is not in the tree (only `netbird.yaml` is) | medium (the tree-wide check fails for everyone) | landed in daemon commits on 2026-12-07 between 10:45 and 10:54; the rpi3 toplevel still evaluates (rc=0 yesterday at the wave commit) | not fixed: another session's in-flight rpi3 work |
| 11 | `checks.x86_64-linux.dns-blocker-render` is red on purpose: ten gateway legs, because `services.dns-blocker.gatewayEnabled` is false since 2026-11-07 and the owner's gateway ruling is open | medium | a `[decision]` row exists in `docs/todo/services.md` | not touched |
| 12 | Gatus answers `401` to tokenless status reads, and `scripts/verify-deployment.sh:160` calls that API without a token | low to medium (that leg of the script cannot pass as written) | read from the script and from two 401 answers | not fixed |
| 13 | The deploy that carried the wave was forced through a guard-trip window by another session and landed with activation exit 4 and 12 smoke failures; services were down at 22:43 | high for the box, not for this plan | the deploying session's report; its service list touches nothing in this wave | not examined further; not re-checked this morning |
| 14 | The task-queue harvester logged `harvest: enqueued repo=SystemNix item="[blocked:deploy] Fix the Local Network Access override format…"` at 21:51:34 yesterday, although the queue doctrine says only `[ready]` rows are harvested | unknown | one journal line | not diagnosed |
| 15 | The box was under IO storms all afternoon and evening (guard trip numbers 14939 to 14996 in the evening report; load 77 to 84; io PSI up to 98 percent), and still shows load 77 at 11:17 today | high for every deploy | journal and `/proc/pressure/io` reads | not investigated; outside this plan |

## Self-review: what I forgot, what I could have done better, what I can still improve

- **Forgot:** the darwin and rpi3-dns evals before the port (d3); the lint verdict of the wave until this morning (statix and deadnix green, nix-import-lint red for a foreign file); a working extension-side probe; the push itself, which another session performed before I got to it.
- **Better:** evaluate every platform that imports a changed file before the port, and run the three tree-wide lints right after it; run the queue-library gate immediately after both halves of a paired edit; dispatch paired edits to one cheap model from the start so one provider limit cannot split them; make a waiter refuse to outlive the deploy it waits for; read a row before dictating a note about it.
- **Still improve:** the probe script's service-worker evaluate (so the extension's own managed settings can be read on a live generation); a tokenless Gatus status read for agents; a documented "red on purpose" marker on fixtures so nobody adds a leg to them again.

## e) WHAT WE SHOULD IMPROVE

| # | Pattern | Impact | Fix |
| --- | --- | --- | --- |
| 1 | Platform proofs follow the files, not the plan's checklist | a wave can break darwin or the Pi for hours before anyone evaluates it | before every port: list the platforms that import each changed file (`rg` on the import sites) and evaluate each toplevel in the frozen worktree |
| 2 | Lint verdicts are assumed when the daemon commits without hooks | three tree-wide checks can go red unnoticed | run `statix`, `deadnix` and `nix-import-lint` as one command right after a port |
| 3 | A fixture that is red on purpose still accepts new legs | new pins that enforce nothing | mark such fixtures in their header (the render test does) and put new legs into a green check first |
| 4 | Doc-count stamps on a hot line without a revision | four re-stamps in 90 minutes, one red gate | name the measured revision in every stamp |
| 5 | Paired edits (queue and library) split across two workers with no immediate gate | 38 minutes of drift | run `scripts/check-todo-system.sh` right after both report |
| 6 | One provider limit can kill most of a worker wave | about an hour lost | arm the cheap model as the fallback from the start (AGENTS.md already names `glm-5.3-flash`) |
| 7 | Deploy refusals are read one at a time | six hours of polling | read the newest deploy log's refusal class before arming anything, and never arm a waiter that could fire after its payload is already live |
| 8 | Agents cannot read a Gatus check's verdict | "green" claims rest on journal absence | give the status API a tokenless read path for loopback, or fix the script leg that already assumes one |

## f) Things to get done next

New queue rows were deliberately NOT minted from this list: the session's intake cap of three rows was spent at planning time. Items marked "row exists" are already on both surfaces; the others are recorded here only.

| # | Task | Impact | Effort | Category | Where it lives |
| --- | --- | --- | --- | --- | --- |
| 1 | Owner ceremony: start KeePassXC, unlock the database, open `chrome://policy` in the main profile, log into Pocket ID through the KeePassXC dialog once | Critical | S | Verification | row exists on both surfaces ("Live-verify KeePassXC passkeys in Helium") |
| 2 | Answer O1 (vault posture a, b or c), then declare the KeePassXC lock settings (T09) | High | M | Feature | row exists ("Decide KeePassXC availability for passkeys") |
| 3 | Add the `keepassxc` user unit started at login (T10), once O1 is a or b | High | M | Feature | same row |
| 4 | Answer O2, then register Quick Unlock's polkit action (T11) | Medium | S | Feature | row exists in `docs/todo/desktop.md` |
| 5 | Register a second Pocket ID authenticator; decide on importing other passkeys (O4, T14) | High (SSO lockout if the only passkey is lost) | S | Security | two decision rows exist in `docs/todo/desktop.md` |
| 6 | Read the extension's own `chrome.storage.managed` on generation 1042 with a working probe (T03.5) | Medium | S | Verification | plan only |
| 7 | Read the Gatus verdict of "Helium Passkey Policy" with a token (T12.6) | Low | S | Verification | plan only |
| 8 | After the next Helium start: confirm the main process command line lacks `WebAuthenticationHybridTransport` (T17.4) | Low | S | Verification | plan only |
| 9 | Flip the FEATURES KeePassXC row to ✅ once item 1 succeeded (T04.5) | Low | S | Documentation | plan only |
| 10 | Fix `platforms/nixos/rpi3/default.nix` lines 346 and 351: restore `platforms/nixos/secrets/netbird-rpi3.yaml` or drop the reference, so `nix-import-lint` is green again | High | S | Bug | another session's rpi3 work; no row minted here |
| 11 | Owner gateway ruling, then rewrite or restore the ten fixture legs so `dns-blocker-render` is green | High | M | Quality | row exists ("Reconcile the dns-blocker render fixture with the gateway-disable decision") |
| 12 | After item 11: confirm the updated Local Network Access leg in `tests/test-dns-blocker-render.nix` passes | Low | S | Verification | part of item 11 |
| 13 | Answer O3: file the upstream comment (plan section 13) or wait for KeePassXC v2.9.0 | Low | S | Upstream | row exists in `docs/todo/upstream.md` |
| 14 | Answer O5: macOS passkey parity or not | Low | S | Decision | row exists in `docs/todo/desktop.md` |
| 15 | Finish the open state of the forced deploy: the failed units and the 12 smoke failures in the 22:39 report | Critical | M | Bug | that session's report and its section (f) |
| 16 | Diagnose why the task-queue harvester enqueued a `[blocked:deploy]` row at 21:51:34 yesterday | Medium | M | Bug | no row minted here |
| 17 | Give agents a tokenless Gatus status read, or fix `scripts/verify-deployment.sh:160` | Medium | M | Tooling | no row minted here; ROADMAP candidate |
| 18 | Make the probe script's service-worker evaluate work, so managed settings can be read directly | Low | S | Tooling | no row minted here |
| 19 | Flip the plan marker to EXECUTED once O1 to O6 are answered or closed | Low | S | Cleanup | plan file |
| 20 | Routine prune: the six `[x]` rows ticked yesterday move to the CHANGELOG at the next prune pass | Low | S | Cleanup | `scripts/prune-done-todos.sh` |
| 21 | Name the measured revision in every doc-count stamp (README line 82) | Low | S | Documentation | ROADMAP fuel |
| 22 | Add "evaluate every importing platform and run the three Nix lints before a port" to the agent guide's port procedure | Medium | S | Process | no row minted here |
| 23 | Re-run `scripts/session-start-probe.sh` at the next session start (not run today) | Low | S | Process | routine |
| 24 | The cache under `/home/lars/.cache/helium-passkeys/` (patches, logs, probe scripts, about 2.3 MB plus research copies) is no longer needed except the probe scripts | Low | S | Cleanup | volatile by design |

## g) Questions I cannot answer myself

1. **Vault posture (gate O1).** Should KeePassXC autostart at login with no idle lock (a), autostart with a longer lock (b), or stay manually started as today (c)? I cannot choose it: it changes when your password vault is open, and you removed an autostart prompt once before (2026-10-06). Tasks T09 and T10 wait for this.
2. **Quick Unlock (gate O2).** Should the polkit action `org.keepassxc.KeePassXC.unlockDatabase` be registered, so the desktop password can unlock the vault through KeePassXC's button? It is a security posture choice; T11 waits for it.
3. **Did the first login work?** After you start KeePassXC, unlock it and log into Pocket ID through the KeePassXC dialog in your main profile: did the KeePassXC dialog appear and did the login succeed? That ceremony is the plan's acceptance test; everything I can measure says the policy is live, and only you can confirm the effect in the real profile.

## State at report time (2026-12-08 11:30)

- `HEAD` `1e744481b` (2026-12-07 23:58:58), tree clean, master in sync with origin since a push at 11:23:21 that this session did not run.
- Live: `system-1042`, boot entry anchored, same boot as yesterday; policy files, textfile and Gatus as in the table.
- Open and owner-gated: T04, T09, T10, T11, T13.4, T14, T19 (gates O1 to O6).
- The plan tombstone reads EXECUTING with "every agent task is done and LIVE; remaining: owner ceremony T04 and owner gates O1-O6".
- No subagent and no background job of this session is running; no worktree of this session exists.
