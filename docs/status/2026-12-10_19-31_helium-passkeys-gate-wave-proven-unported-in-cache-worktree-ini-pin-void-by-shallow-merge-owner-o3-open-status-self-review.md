> **Corrected 2026-12-15 (`ccc681c33`).** Three claims of this wave did not hold. (1) The `keepassxc` user unit it shipped started KeePassXC bare and without a database: it aborted with a core dump whenever niri was not listening and hit the start limit on 2026-12-11; since 2026-12-15 the unit starts through `pkgs/wayland-wait-gate.nix` with the database path. (2) The Quick Unlock action was unknown after a switch because the running polkitd never re-read its action directory and nothing reloaded it: switch-to-configuration-ng reloads a changed unit only with `X-ReloadIfChanged`, and a `reloadTriggers` entry never fires in a switch that also changed the system path; since 2026-12-15 polkit has `reloadIfChanged = true`, no `reloadTriggers` (nixpkgs warns on the pair), and the rules and policy files as `restartTriggers` entries. (3) The gauges `system_keepassxc_running` and `system_keepassxc_proxy_alive` could never read 1, because `pgrep -x keepassxc` does not match the wrapper's `comm` name `.keepassxc-wrap`; they match the command line since 2026-12-15. Evidence and lessons: `docs/status/2026-12-15_07-27_helium-passkeys-gate-selftest-10-of-10-in-sandbox-polkit-fix-redesigned-to-reload-if-changed-nothing-in-master-probe-evals-still-red-live-state-moved-since-12-12-status-self-review.md` and the 2026-12-15 close-out report beside it; `docs/agents/desktop.md` "GUI user units start through the Wayland gate"; `docs/agents/systemd.md` "polkit reads a new action only after a reload".

# Helium passkeys, owner-gate wave (T09, T10, T11, T19): proven in a worktree, NOT in master; one pin voided by a shallow merge; O3 open

**Report time:** `date` → `2026-12-10 19:31:32 CET`. The request was issued around 03:06 the same day. Two context resets happened before this file existed, so the owner waited over 16 hours for it (section d, D1).
**Session window:** 2026-12-08 13:19 → 2026-12-10 19:31 (work until 04:22, idle until the owner's go at about 19:27).
**Plan:** `docs/planning/2026-12-06_20-22_SUPERB-helium-passkeys-policy-fix-vault-reachability-and-regression-pins.md`, marker line 4 reads EXECUTING.
**HEAD at report time:** `git rev-parse --short HEAD` → `4318b61dc` (2026-12-10 19:28:30). Base of the unported wave: `1832f4735`. Master has moved 257 commits since that base.
**Owner instruction after the snapshot (about 19:27):** break the work into steps, execute and verify one at a time, keep going until everything works. Section (f) is that list; section h logs what landed after this snapshot.

## 0. Where everything is

| What | Where | State |
| --- | --- | --- |
| The upstream comment draft, postable as it stands | `docs/drafts/2026-12-07_keepassxc-10471-trigger-unlock-comment.md` | In the repo, committed `43ac9fd09` (2026-12-09 02:46), 85 lines, 6392 bytes. NOT posted (owner gate O3). Post command, also in plan section 13: `gh issue comment 10471 --repo keepassxreboot/keepassxc --body-file docs/drafts/2026-12-07_keepassxc-10471-trigger-unlock-comment.md` |
| The code wave: 8 files, +214/−10 | worktree `/home/lars/.cache/helium-passkeys/wt-gates`, detached at `1832f4735`, uncommitted | NOT in master, NOT deployed. Seven of the eight files are unchanged on master since the base; `platforms/nixos/system/configuration.nix` changed there (+85/−13) |
| Proof run, 12 legs | `~/.cache/helium-passkeys/logs/prove-gates/` (`summary.txt`, one `.out` and `.err` per leg) | ran 2026-12-09 02:18 to 02:46 |
| Ini merge probes | `~/.cache/helium-passkeys/settings-merge-probe{,-render,-variants}.nix`; rendered files `/nix/store/27n567w5c7lmzawvax07mxzfwc4jxqvs-settings-merge-probe` and `/nix/store/lv67n8pd26vmc4wj5851cb8z7cx18gnn-settings-merge-probe-variants` | 10 cases, 2026-12-10 03:4x |
| Vault file search | `~/.cache/helium-passkeys/logs/vault-search-20261210.txt` | zero files, 04:10 to 04:18 |
| Live system | generation `system-1043`, `/nix/store/67h6lzd4wj8703w061m4w16g78l13sig-nixos-system-evo-x2-27.05.20261201.c555305`, equal to `/run/current-system` | WITHOUT the wave |
| Previous report | `docs/status/2026-12-08_11-16_helium-passkeys-plan-agent-work-complete-live-gen-1042-rows-docs-flipped-three-lints-read-owner-gates-open-status-self-review.md` | committed `567c35ed4` |

The eight files of the wave:

| File | Task | Change |
| --- | --- | --- |
| `platforms/common/programs/keepassxc.nix` | T09 | `Browser.UnlockDatabase = true`, `Security.LockDatabaseScreenLock = true`, and on Linux `Security.LockDatabaseIdle = false` (the MacBook keeps the 15-minute default). This is the file with the defect (d, D3) |
| `platforms/nixos/desktop/niri-wrapped.nix` | T10 | new `systemd.user.services.keepassxc`: After and PartOf `graphical-session.target`, `ExecStart = lib.getExe pkgs.keepassxc`, `Restart=on-failure`, RestartSec 5, start limit 3 in 120 s, WantedBy `graphical-session.target`; no `hardenUser` on purpose (its 512M MemoryMax can kill an Argon2 key derivation; the app needs the proxy socket) |
| `platforms/nixos/users/niri-session-manager-apps.nix` | T10 | `org.keepassxc.KeePassXC` moved from `singleInstanceApps` to `skipApps` (the helium single-writer carve-out); its `appMappings` entry removed |
| `modules/nixos/desktop/keepassxc-quick-unlock.nix` (new) | T11 | `services.keepassxc-quick-unlock.enable`; a `runCommand` package that carries only `share/polkit-1/actions/org.keepassxc.KeePassXC.policy` out of `pkgs.keepassxc` into `environment.systemPackages`; asserts `security.polkit.enable` |
| `platforms/nixos/system/configuration.nix` | T11, T19 | `keepassxc-quick-unlock.enable = true;` and the policy literal replaced by the shared `keePassXcBrowserSettings` |
| `platforms/common/browser-extensions.nix` | T19 | new `keePassXcBrowserSettings = { passkeys = true; passkeysFallback = true; }` |
| `platforms/darwin/programs/chrome.nix` | T19 | `environment.etc."chromium-managed-preferences/org.chromium.Chromium.extensions.oboonakemofpalcgghocfoadofidjkkk.plist".text` (hand-written plist, key `settings` holding the JSON string); `chrome-apply-policies` installs it as a managed preference of `$SUDO_USER` under `/Library/Managed Preferences/<user>/` |
| `flake/parts/checks/browser-policy-guards.nix` | T19 | leg 4 "macOS parity": exactly one such plist, one key, `settings` equal to the Linux value |

## Scope line

### Verified in this session

| Claim | Command or artifact | When |
| --- | --- | --- |
| Time and HEAD above | `date`, `git rev-parse --short HEAD`, `git log -1` | 19:31 |
| The wave is uncommitted: 8 files, +214/−10, at `1832f4735` | `git -C ~/.cache/helium-passkeys/wt-gates diff --stat`, `git worktree list` | 19:31 |
| 257 commits between the wave's base and master | `git rev-list --count 1832f4735..HEAD` | 19:31 |
| Only `platforms/nixos/system/configuration.nix` differs on master between base and HEAD among the eight files | `git diff --stat 1832f4735..HEAD -- <the 8 files>` | 19:3x |
| Proof run: p1 evo-x2 toplevel rc=0 1014 s; p2 darwin rc=0 139 s; p3 rpi3-dns rc=0 106 s; p4 evo-x2 renders rc=0 72 s; p5 darwin renders rc=0 10 s; p6 check names rc=0; p7 realise ini rc=0 0 s; p8 realise policy rc=0 6 s; p9 lints rc=1 112 s; p10 browser-policy-guards rc=0 61 s; p11 session-config check rc=0 172 s; p12 plistlib rc=0 | `~/.cache/helium-passkeys/logs/prove-gates/summary.txt`, re-read 03:31 | run 2026-12-09 02:18 to 02:46 |
| `{ Security.A = true; Browser.Enabled = true; } // { Security.B = false; }` renders an ini that has no `A`; one literal with both dotted keys keeps both; the nested form keeps both | `nix eval --impure --json --file settings-merge-probe-render.nix cases` rc=0 (1 s), `nix build --impure --no-link --print-out-paths --file settings-merge-probe-render.nix rendered` rc=0 (6 s), then `cat` of the four files | 03:4x |
| Six more cases: the right-hand side of `//` always replaces the whole `Security` section, whatever the order or the nesting; the left side survives only when the right side is empty | `settings-merge-probe-variants.nix`, eval rc=0 (2 s), build rc=0 (10 s) | 03:4x |
| Live generation is `system-1043` and anchored: `/run/current-system` equals the newest `system-N-link` | `readlink /run/current-system`, `ls /nix/var/nix/profiles/` | 03:39 and 19:31 |
| Quick Unlock's action is not registered live | `pkaction --action-id org.keepassxc.KeePassXC.unlockDatabase` → `No action with action id org.keepassxc.KeePassXC.unlockDatabase` | 03:39 and 19:3x |
| Live KeePassXC ini is a read-only store file with exactly the declared keys | `readlink ~/.config/keepassxc/keepassxc.ini` → `/nix/store/l7hjmxpyf9v6hly3174xjmixi0b30bk7-home-manager-files/.config/keepassxc/keepassxc.ini`; `cat`: `[Browser] Enabled=true, UpdateBinaryPath=false`, `[GUI] ApplicationTheme=dark, CompactMode=true` | 03:39 |
| The KeePassXC policy in Helium's managed file has the fixed shape | `grep` of `/etc/chromium/policies/managed/extra.json`: `"oboonakemofpalcgghocfoadofidjkkk":{"settings":{"passkeys":true,"passkeysFallback":true}}` | 03:39 |
| No KeePassXC database file on evo-x2 within the searched scope | `find / -xdev` with `/nix /proc /sys /run /dev /tmp` pruned, and `/data /mnt` to depth 7, for `*.kdbx`, `*.kdb`, `*.kdbx.key`: zero files; log `vault-search-20261210.txt` | 04:10 to 04:18 |
| Box at report time: load 20.9 / 37.1 / 35.6, io PSI some avg10 3.68 % avg60 6.29 %, MemAvailable 30.2 GB, boot `9d597963` | `/proc/loadavg`, `/proc/pressure/io`, `/proc/meminfo` | 19:31 |
| The memory guard tripped at 19:26:06; two deploy attempts by other sessions were refused today by the trip-recency gate | `/var/lib/memory-emergency-guard/last-trip`; tails of `/var/log/systemnix-deploys/2026-12-10_02-44-52.log` and `2026-12-10_11-46-24.log` (both `deploy exited code=12` after 1 s) | 03:39, 19:3x |
| My five commits exist | `git log -1` for `567c35ed4`, `bd17ae30a`, `795189644`, `2bc17e6a0`, `43ac9fd09` | 03:39 |
| Gatus verdict for the policy check: endpoint 380 "Helium Passkey Policy", 104 of 104 stored results success, 60 of 60 hourly up since 2026-12-07 23:00 (58 of 60 in the 22:00 hour), two UNHEALTHY episodes during the storm (21:25:20 to 21:26:10 and 21:31:35 to 21:32:48 UTC on 2026-12-07), 0 alerts | `sudo -n sqlite3 -readonly /var/lib/private/gatus/gatus.db` | 2026-12-08 |
| The running Helium (PID 2686145, started 2026-12-08 04:09:14) and its wrapper carry no `WebAuthenticationHybridTransport` flag; capability probe on generation 1042: `hybridTransport: true`, `userVerifyingPlatformAuthenticator: false` | `/proc/<pid>/cmdline`, the CDP probe in a throwaway profile | 2026-12-08 |
| A remote-debugging client cannot attach to extension targets: port and pipe transports, with and without `--enable-unsafe-extension-debugging`, all answer "Not allowed" | `cdp-probe3.mjs`, four runs | 2026-12-08 |

### NOT verified here

- **The wave is not ported and not deployed.** Nothing of T09, T10, T11, T19 is live.
- **The wave's own rendered ini was never printed.** The defect in D3 was found with the probe on the option type in isolation. Leg p7 realised the ini store path in 0 s and I did not `cat` it.
- **No negative proof for the darwin parity leg** of `browser-policy-guards.nix`: no mutated plist was run against it.
- **The realised policy package's content was not read** (p8 realised the path, nothing more).
- **The macOS side.** Helium's base bundle id on macOS (`org.chromium.Chromium` is taken from Chromium's `BaseBundleID()`; a code search in `imputnet/helium` found no override), the managed-preference install, `chrome://policy` on the MacBook: no Mac access.
- **The Chromium source report** about `TargetHandler::AttachToTarget` returning `kNotAllowedError` (CL `de3302be`): a subagent's reconstruction from a 142 snapshot plus diffs, not read at tag 158.
- **The textfile metrics** `system_helium_passkey_policy_ok 1` and `system_keepassxc_running 0`: read at 03:06 before the first context reset, not re-read (same generation).
- **The vault search's blind spots:** directories unreadable for `lars`, anything deeper than 7 under `/data` and `/mnt`, other file names.
- `scripts/session-start-probe.sh`, `scripts/backlog-flow.sh` and the TODO gate: not run today.
- Facts marked "(carried)" come from the compacted context and were not re-read in this one.

## a) FULLY DONE

| # | Item | Evidence |
| --- | --- | --- |
| A1 | T12.6: the Gatus verdict path. The status API is OIDC-gated, so the verdict comes from gatus's sqlite. Closed with the numbers in the scope line | sqlite read 2026-12-08 (carried); the recipe is committed in `docs/agents/monitoring.md:36` (line re-read 19:3x) |
| A2 | T17.4: the wrapper passes no hybrid-transport flag and Helium reports `hybridTransport: true` | cmdline read and probe 2026-12-08 (carried) |
| A3 | T03.5: closed as a measured negative. Extension targets are closed to remote-debugging clients; the options page path (`options/options.html`) and the installed version (1.10.4.1) are recorded | four probe runs 2026-12-08 (carried) |
| A4 | Owner answers O1 = (a), O2 = yes, O5 = yes recorded in plan section 8 | `43ac9fd09`; plan line 328 re-read 19:28 |
| A5 | The upstream comment as a standalone postable file, and the post command in plan section 13 | `43ac9fd09`; file re-read 19:3x (85 lines); plan line 376 |
| A6 | Two lessons in the agent guides: a wave's proof follows the changed files in the frozen worktree and ends with the three lints (`docs/agents/nix-flakes.md:154`); read one check's verdict from gatus's sqlite (`docs/agents/monitoring.md:36`) | `795189644`, `2bc17e6a0` (2026-12-08 16:28:36); lines re-read 19:3x |
| A7 | The 11:16 report of 2026-12-08 and its README addendum | `567c35ed4`, `bd17ae30a` |
| A8 | The lost ini key is root-caused: a shallow `//` over dotted keys (D3), with ten rendered cases in the store | probes 03:4x |
| A9 | There is no KeePassXC database file on evo-x2 in the searched scope | `find`, 04:10 to 04:18 |

## b) PARTIALLY DONE

Every item here lives only in the worktree. Each was proven by the run of 2026-12-09 (three toplevels rc=0) and by its own leg, and none is ported.

| Item | What works, with evidence | What is open | Blocker | Effort |
| --- | --- | --- | --- | --- |
| **T09** vault posture: no idle lock on Linux | darwin render keeps `Security.LockDatabaseScreenLock = true` (p5) | The Linux ini loses `Security.LockDatabaseScreenLock = true` (D3). The fix (nested `Security` attrset) is proven by the probe's `nested` case, not yet applied in the worktree | none | S |
| **T10** autostart unit and session-manager carve-out | p4: the unit renders with `ExecStart …keepassxc-2.8.0/bin/keepassxc`, Restart on-failure, WantedBy `graphical-session.target`; the session TOML lists the app-id under `[skip_apps]`; p11: `vm-test-run-niri-session` built rc=0 | Not ported; never started live; `keepassxcUnitFileText` is null (HM does not expose the unit file through `xdg.configFile`) | port, deploy | S after the port |
| **T11** Quick Unlock polkit action | p4: `polkitEnabled` true, policy package `/nix/store/rwsi2gp0…-keepassxc-quick-unlock-policy`, KeePassXC itself not in `systemPackages`; p8 realised it | File content not read; `pkaction` still answers "No action" live; not ported | port, deploy | S |
| **T19** macOS policy parity | p10: `browser-policy-guards` built green with the parity leg; p12: `plistlib` parsed the plist to `{'settings': '{"passkeys":true,"passkeysFallback":true}'}` | No negative leg; bundle id and effect unproven on a Mac; the Mac needs a deploy plus `chrome-apply-policies` | owner (Mac) | S here, M with the Mac |
| **O3** upstream comment | Draft file and post command exist (A5) | Decision open since 2026-12-07; nothing posted | owner | S |
| **T20** docs agree with the live state | Earlier tasks are documented since 2026-12-08 | Everything about this wave: rows, CHANGELOG, `docs/agents/desktop.md:117`, `FEATURES.md:208`, the plan marker | port and deploy | S |

## c) NOT STARTED

| Item | Why not | Priority |
| --- | --- | --- |
| Port of the wave to master (apply check against 257 newer commits, apply, intent-to-add the new module, parse, lints, targeted evals) | The ini defect had to be found first; then the owner ordered report-then-wait | critical |
| Deploy through `scripts/deploy-when-quiescent.sh --fire` | Nothing to deploy before the port; the guard tripped at 19:26:06, the gate wants 60 minutes without a trip | critical |
| Live proofs after the switch: `pkaction`, the unit, the ini, the deploy anchor | Needs the deploy | critical |
| Rows and docs for the wave: `docs/todo/desktop.md:66,210,211`, `docs/todo/upstream.md:497`, `CHANGELOG.md`, `docs/agents/desktop.md:117`, `FEATURES.md:208`, plan lines 4 and 5, the HELP text at `modules/nixos/services/system-health.nix:2259` ("the vault is closed most of the day by choice" becomes false) | Needs the port | high |
| Negative legs for the darwin parity leg and for the ini content | Not written | high |
| Annotation of the 2026-12-08 11:16 report | Its lint reading predates the foreign red finding | medium |
| T04: one real passkey ceremony in Helium through KeePassXC | Owner hands; no database exists on evo-x2 (A9) | critical for the feature, owner |
| O4: second Pocket ID authenticator, passkey import (`docs/todo/desktop.md:64,65`) | Owner hands | owner |
| Mac steps for T19: darwin deploy, `chrome-apply-policies`, `chrome://policy` | No Mac access | owner |
| HARVEST of section (f) into the queue | No rows minted in this session: the plan's cap of 3 new queue rows was spent on 2026-12-06 (plan lines 29 and 337) | medium |

## d) TOTALLY FUCKED UP

### Mine

**D1. No report for over 16 hours.** The request came around 03:06. The first attempt spent 03:27 to 04:22 on extra probes (two probe runs, a seven-minute disk search) and was cut by a context reset before one line was written; the second started at 19:27. Severity: the owner's question went unanswered for a whole day. Root cause: I verified before I wrote. Mitigation from now on: write first with a "NOT verified" list, verify after.

**D2. Real work parked in a `~/.cache` worktree for about 47 hours.** The wave (8 files, +214/−10) has been an uncommitted diff in `/home/lars/.cache/helium-passkeys/wt-gates` since 2026-12-08 20:10. It is invisible to `git status`, `git log`, the plan marker and every message. Severity: high. The owner could not see the work, and an uncommitted worktree diff is one careless `git worktree remove` from gone. Root cause: I followed the AGENTS.md rule (worktrees under `~/.cache/<topic>/`, and the plan's own T01.2 names that path) and never announced it.  Mitigation: port now (section h), and the convention question (g, question 2).

**D3. Three green toplevels and five green proof legs hid a wrong render.** On Linux the wave's ini loses `Security.LockDatabaseScreenLock = true`; `[Security]` holds only `LockDatabaseIdle=false`. I found it at 03:1x today, 24 hours after the green run, and only because I finally looked at the file text. Root cause, proven at 03:4x: plain Nix, not the module system. `{ Security.LockDatabaseScreenLock = true; }` is sugar for a nested attrset, and `//` is shallow, so
`… // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux { Security.LockDatabaseIdle = false; }`
replaces the whole `Security` section on Linux. Effect today: none, because KeePassXC's default for that key is `true` (`src/core/Config.cpp`, carried). But the pin that T09 asked for is void, and a later change of the default would pass unnoticed. Fix: S, the nested form; proven by the probe's `nested` case.

**D4. I mis-diagnosed D3 and wrote the wrong mechanism down.** I called it an "ini type trap" in the module system, went reading `lib/types.nix` (`attrsWith`, about lines 1340 to 1420) and noted it as "two definitions that each carry a dotted key". `{a} // {b}` is one definition. The real cause is the class AGENTS.md records twice (freeze 67: `// { timers = …; }` dropped eight timers). Cost: about 20 minutes and a wrong note in my working context. Corrected by the variants probe.

**D5. About 5 hours lost to the blocking `question` tool** (2026-12-08, the gate form). The session stood still until the owner answered.

**D6. O3 asked twice, still open.** The second ask went through a form again instead of naming the file. The owner's answer was the `~/.cache` complaint. The draft has existed since 2026-12-07 (as a file since 2026-12-09 02:38).

**D7. The plan marker is stale and contradicts itself.** Line 4 still describes 2026-12-07 23:25 ("every agent task is done and LIVE … remaining: owner ceremony T04 and owner gates O1-O6"); line 5 still says "PLANNED. Not executing." Nobody reading the plan can see that a wave is in flight.

**D8. The session's todo list went stale**, then empty in the resets (recreated at 19:28).

**D9. The `~/.cache` layout itself.** I followed the rule and did not raise the friction with the owner before it became a complaint. Not changed silently; question 2.

### Noticed, not mine

**N1. `nix-import-lint` is red on master without my wave.** p9 (2026-12-09 02:42) failed with two findings only: `platforms/nixos/rpi3/default.nix:346,351` reference `../secrets/netbird-rpi3.yaml`; the tracked file is `platforms/nixos/secrets/netbird.yaml`. The lines are still in HEAD (19:3x). Another session has that file uncommitted right now, so I did not touch it.

**N2. Tokenless Gatus callers are dead since the API is OIDC-gated:** `scripts/verify-deployment.sh:160,167` and the DMS widget `ServiceHealthWidget.qml:20` (`401 token is missing or invalid` on loopback, `/metrics` 404). Noticed 2026-12-08, not fixed.

**N3. The macOS JSON policy channel looks inert.** `/etc/chrome/policies/managed` and its copy under `/Library/Application Support/Google/Chrome/policies/managed` are read by no Chromium on a Mac: the loader source has no policy directory on macOS (my read of `policy_loader_mac.mm`, plus the subagent brief). If that holds, the MacBook gets none of the JSON policies (SearXNG search provider, uBlock filters, the extension force-install list). Not verified on a Mac.

**N4. No vault on evo-x2, and a read-only ini.** The autostart unit will open KeePassXC's start screen. The ini is a store file, so KeePassXC cannot remember a last database or any setting. Opening the vault stays one manual step per login. The feature's actual goal, a passkey ceremony through KeePassXC (T04), has never run.

**N5. Deploy refusals all day.** The guard tripped at 21:14 and 21:16 on 2026-12-09 and at 03:37, 04:02 and 19:26 today (among others); two attempts by other sessions were refused (02:44:53, 11:46:25). Generation 1043 is from 2026-12-08.

**N6. KeePassXC is not running on evo-x2** (no process at 03:39 and 19:3x). Expected before the wave: today a passkey request falls through to Helium's native flow.

## e) WHAT WE SHOULD IMPROVE

| # | Improvement | Impact | Concrete fix |
| --- | --- | --- | --- |
| E1 | Report first, verify after | a day without an answer (D1) | write the file at once with a "NOT verified" list; verify afterwards and append |
| E2 | Announce every unported wave | 47 hours of invisible work (D2) | the message that creates a worktree names path, base and files and says "NOT in master"; the plan marker names waves in flight |
| E3 | Keep unported work on a committed local branch | an uncommitted worktree diff can vanish | `wave/<topic>` branch instead of a detached diff: visible in `git branch`, nothing lost, master untouched (needs the owner's word, since the rule is "never commit") |
| E4 | Render proofs print the artifact and parse it | a void pin behind five green legs (D3) | every generated file in a wave gets `cat` plus a real parser (ini: `configparser`; plist: `plistlib`; JSON: `env jq`); rc=0 is not a render proof |
| E5 | Pin content, not shape | the guard check accepted the wrong ini | assert the two keys per platform in `browser-policy-guards`, with a negative leg |
| E6 | Lint the shallow merge on settings attrsets | the same `//` class as freeze 67 | extend `scripts/audit-serviceconfig-merge.sh` to `x = { … } // { … }` where both sides define paths of one section; add the dotted-key form to the `//` lesson in AGENTS.md |
| E7 | Never block on the `question` tool | 5 hours (D5) | ask in the message, name the file, continue with unblocked work |
| E8 | Worktree and scratch location | the owner cannot find the work | owner decision (question 2); AGENTS.md changes in the same commit |
| E9 | Interim reports at natural pauses | the 02:46 proof run was one | a five-line state message after each proof run or port |
| E10 | Todo list hygiene | lost in the resets | update the list with every step |
| E11 | Subagent limits | one subagent died with zero tool calls | `glm-5.4` has a 5-hour limit (it reset 2026-12-09 01:22:27); resume by `agent_send` with `model` and `provider: zai`; `agentic_fetch` ran on an unknown model, so prefer `fetch` |
| E12 | Read structured files with a parser | one `grep` on the single-line `extra.json` flooded the context | `env jq` for JSON reads |

## f) Next tasks (43, ranked)

Impact: Critical, High, Medium, Low. Effort: S under 30 min, M 30 min to 2 h, L over 2 h. Route: `wave` is part of the port; `after-deploy` needs the switch; `owner` is the owner's hands; `row` needs a queue row that this session did not mint.

| # | Task | Impact | Effort | Category | Route |
| --- | --- | --- | --- | --- | --- |
| 1 | Fix T09: nested `Security` attrset in `platforms/common/programs/keepassxc.nix` | Critical | S | Bug | wave |
| 2 | Re-prove in the worktree and print the artifacts: Linux ini with both keys, darwin ini with `LockDatabaseScreenLock` only, the unit, the session TOML, the plist | Critical | M | Quality | wave |
| 3 | Pin the ini content in `checks.x86_64-linux.browser-policy-guards` for both platforms | High | S | Quality | wave |
| 4 | Negative legs: a mutated plist and a mutated ini must fail the guard check | High | S | Quality | wave |
| 5 | Read the realised policy package and `diff` it with `pkgs.keepassxc`'s file | Medium | S | Quality | wave |
| 6 | Port: `git apply --check` against HEAD, apply, `git add -N` the new module, parse all eight files | Critical | M | Feature | wave |
| 7 | Three lints on the ported tree (expect only the two foreign findings of N1) | High | S | Quality | wave |
| 8 | Targeted evals on the shared tree at a quiet moment (evo-x2 and darwin toplevel) | Critical | M | Quality | wave |
| 9 | Deploy through `bash scripts/deploy-when-quiescent.sh --fire`; a refusal ends the attempt | Critical | M | Feature | after port |
| 10 | Live proofs: `pkaction` lists the action; the unit is active with exactly one process; the ini shows both keys; `readlink /run/current-system` equals the newest `system-N-link` and the log carries `✓ Boot-entry anchored` | Critical | S | Quality | after-deploy |
| 11 | T04: one real passkey ceremony in Helium through KeePassXC | Critical | S | Feature | owner, `TODO_LIST.md:1305` |
| 12 | `docs/todo/desktop.md:66,210,211`: record the rulings O1 = (a), O2 = yes, O5 = yes and set each row's real state | High | S | Documentation | after port |
| 13 | `docs/todo/upstream.md:497` (O3 row): point at the drafts file and the post command | Medium | S | Documentation | now |
| 14 | `CHANGELOG.md`: one entry for the wave | Medium | S | Documentation | after-deploy |
| 15 | `docs/agents/desktop.md:117`: vault posture, Quick Unlock, the macOS channel | High | S | Documentation | after port |
| 16 | `FEATURES.md:208`: KeePassXC row | Low | S | Documentation | after port |
| 17 | Plan lines 4 and 5: current state, and the in-flight wave | Medium | S | Documentation | now |
| 18 | `docs/agents/nix-flakes.md`: the dotted-key `//` lesson and "print the artifact" | High | S | Documentation | now |
| 19 | Project `AGENTS.md`: the macOS half of the Chromium `3rdparty` bullet | Medium | S | Documentation | after port |
| 20 | Annotate the 2026-12-08 11:16 report | Medium | S | Documentation | after port |
| 21 | `docs/status/README.md`: addendum for this report | Medium | S | Documentation | now |
| 22 | N1: `netbird-rpi3.yaml` findings make `nix-import-lint` red on master | High | S | Bug | foreign (file modified by another session) |
| 23 | N2: token or loopback path for the two tokenless Gatus callers | Medium | M | Bug | row |
| 24 | N3: verify the Mac's `chrome://policy`, then move the darwin policies to managed preferences or document the gap | High | M | Bug | owner (Mac), row |
| 25 | `ExecStart = keepassxc <database>` once the vault path is known (question 3) | High | S | Feature | owner |
| 26 | A writable ini for KeePassXC, so it can remember the last database | Medium | M | Feature | row |
| 27 | macOS autostart for KeePassXC, parity with O1 | Low | M | Feature | decision |
| 28 | O4: second Pocket ID authenticator and passkey import (`docs/todo/desktop.md:64,65`) | High | S | Feature | owner |
| 29 | Verify the Chromium `de3302be` claim at tag 158 or drop it from any durable doc | Low | S | Documentation | row |
| 30 | `keepassxcUnitFileText` is null: find the attribute that exposes the HM user unit text, or pin the unit through `systemd.user.services` | Low | S | Quality | row |
| 31 | `modules/nixos/services/system-health.nix:2259`: the HELP text "the vault is closed most of the day by choice" becomes false; decide whether `system_keepassxc_running 0` should alert | Medium | S | Quality | with the port |
| 32 | Quick Unlock live: lock the session, come back, unlock through the button, see the DMS polkit prompt | Medium | S | Quality | after-deploy, owner |
| 33 | Logout and login: exactly one KeePassXC, and the start limit does not leave it dead | Medium | S | Quality | after-deploy, owner |
| 34 | Pre-commit guard for shallow merges on settings attrsets (E6) | Medium | M | Quality | row |
| 35 | Render-proof helper used by every wave proof (E4) | Medium | S | Quality | row |
| 36 | AGENTS.md: announce unported waves; never block on the question form; report first | High | S | Documentation | now (E2, E7, E1) |
| 37 | Worktree and scratch location (E8): AGENTS.md rule change in the same commit | High | S | Documentation | question 2 |
| 38 | `wave/<topic>` local branches instead of uncommitted worktree diffs (E3) | Medium | S | Process | owner's word |
 Low | S | Cleanup | row |
| 40 | Remove `wt-gates` and trash the scratch dir after the port | Low | S | Cleanup | after port |
| 41 | AGENTS.md: the `glm-5.4` limit, the `agent_send` resume recipe, the `agentic_fetch` model | Low | S | Documentation | row |
| 42 | Re-run `scripts/session-start-probe.sh` and `scripts/backlog-flow.sh` | Low | S | Quality | row |
| 43 | HARVEST this list under the intake rules (no rows minted here) | High | S | Documentation | next session with intake |

## g) Questions I cannot answer myself

**Question 1 (O3). Should the comment be posted, and as what?**
The draft is `docs/drafts/2026-12-07_keepassxc-10471-trigger-unlock-comment.md`. It is a comment on keepassxreboot/keepassxc#10471 ("Database unlock dialog does not open with Passkeys"). It quotes the maintainer's line, starts with `@varjolintu`, shows the code path at named commits in keepassxc-browser 1.10.4.1 and KeePassXC 2.8.0 (the passkey functions call the association test without `triggerUnlock`, so a locked database answers with an error and the page sees "Passkeys request canceled"), proposes a three-step change in the extension, and closes with what was not tested.
What I tried: drafted it, checked the cited lines at the named commits (plan T13.3), extracted it to a file, printed it once in the session. Why I cannot decide: it goes out under the owner's GitHub identity and pings a maintainer. Options: (a) post as it stands with the command above; (b) post without the `@varjolintu`; (c) drop it.

**Question 2. Where should unported work and scratch live, instead of `~/.cache`?**
What I tried: read AGENTS.md (it prescribes `~/.cache/<topic>/` for worktrees and intermediates, a rule born from the `/tmp` wipes of 2026-10-17) and the plan (its T01.2 names `~/.cache/helium-passkeys/wt`).  I can pick a directory, but not the one the owner will look at, and the rule is the owner's. My default if you say nothing: a committed local branch `wave/<topic>` for every unported wave (visible in `git branch`, nothing to lose), worktrees under `~/projects/SystemNix-worktrees/<topic>`, and the AGENTS.md rule changed in the same commit.

**Question 3. Which KeePassXC database should open at login, and where is it?**
What I tried: a name search of `/home/lars` (2026-12-08) and today's search of the root filesystem (pruned `/nix /proc /sys /run /dev /tmp`) and of `/data` and `/mnt` to depth 7 for `*.kdbx`, `*.kdb`, `*.kdbx.key`: zero files. No path is named in the plan, the repo or the reports. Without it the autostart unit opens the start screen and the first ceremony needs a new database (a password and, if wanted, a key file are yours to choose).

## h) Execution log after the snapshot

- 19:27: owner's instruction to execute in steps until everything works. Order: report (this file), README addendum, the ini fix and its content pin, proofs, port, lints, rows and docs, deploy when the gate allows, live proofs.
- 2026-12-10 21:58: the wave (now nine files) was ported into the shared tree and committed by the daemon at 22:20; proven on master `d04c01621`; not deployed by this session. Outcome, live reads and the open points are in `docs/status/2026-12-11_15-50_helium-passkeys-gate-wave-in-master-proven-live-markers-read-unanchored-switch-pkaction-open-three-silent-turns-status-self-review.md`.
