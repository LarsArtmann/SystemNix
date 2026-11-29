# LAN SSH drops and the hotspot fallback: both diagnosed; the reachability trigger is landed upstream (local, unpushed) and its VM legs are still open

**Session:** interactive chat session on evo-x2, 2026-11-29 04:29 to 05:28 CET. Owner questions: why LAN SSH to `192.168.1.150` dies with `client_loop: send disconnect: Broken pipe` when the internet is down, then: the Wi-Fi fallback (the girlfriend's hotspot) moves no data until the LAN cable is pulled, and the IP changes. **Written at 05:28 CET on the owner's stop-and-wait order: nothing after this report was done.**

## Scope

**Pinned at report time:** SystemNix `fbaad3df8` (05:27:50), nixos-modules `e3f7804` (05:24:54; local master, 7 ahead of `origin/master`, NOT pushed, tree clean), SystemNix `flake.lock` still pins nixos-modules `c71453a`.

**Verified here (command, time, result):**

- `cat /etc/ssh/sshd_config` (04:3x): `ClientAliveInterval 300`, `ClientAliveCountMax 2`, `UseDns no`.
- `ss -tnpo state established '( sport = :22 or dport = :22 )'` (04:3x): 7 established sessions from `192.168.1.22`, one outbound ssh to GitHub from `192.168.1.200`.
- `journalctl -u sshd --since "7 days ago"` classified with `grep -oE` + `sort | uniq -c` (04:3x): 1,179 `session closed for user`, 2 `Connection closed by IP`, 0 `Timeout, client not responding`, 0 `Connection reset by`. Journal retention starts 2026-11-21 13:04.
- `journalctl --list-boots` (04:3x): 9 boots since 11-21 13:04; evidence-pull reports exist under `docs/status/tasks/` for 7 of the 8 boot-ends (ids `69ee350d`, `3aa71817`, `a95832c5`, `27ec3ede`, `b4931451`, `8b31b428`, `0737ecd7`).
- Time-windowed journal reads (04:4x): kernel `eno1: Link is Down` at 2026-11-27 02:36:41 and `Link is Up - 2.5Gbps/Full` at 05:06:41; keepalived `Entering FAULT STATE` / `Entering MASTER STATE` at the same seconds; `wifi-failover-watch` `FAILOVER` 02:36:42, `RESTORE` 05:06:42. Live A/B (04:5x): `journalctl --since "2026-11-27 02:36:30" --until "2026-11-27 02:37:00" _TRANSPORT=kernel` finds the line (1 hit), the same window with `-k` finds 0.
- `nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device status` and `nmcli ... connection show` (04:5x): `wlan0:disconnected`, profile `Kittyspot` autoconnect yes priority 100. `nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list` (04:5x): `UPC244705697`, `SugarDaddy`, `UPC504705697`; no `Kittyspot`. `cat /sys/class/net/wlan0/operstate` = `down` (04:5x).
- `pgrep -af zellij | scripts/redact-argv.sh` (04:3x): no zellij process on evo-x2. `/etc/systemd/logind.conf`: `KillUserProcesses=false`.
- iputils source, realised from the binary cache (05:0x): `/nix/store/q5mlmdp5ngzbxl0m7rgg6ciqik06jsng-source/ping/ping.c:752-775`, `bind_to_device()` calls `SO_BINDTODEVICE` for `-I <iface>`.
- Upstream checks, all built from the working tree that is now `e3f7804` (05:23 to 05:26): `nix build .#checks.x86_64-linux.wifi-failover-contract --no-link --print-out-paths -L` rc=0 (it also builds the watch script through `writeShellApplication`, so shellcheck ran there); `nix build .#checks.x86_64-linux.options-readme-drift .#checks.x86_64-linux.options-json .#checks.x86_64-linux.tests-wiring --no-link --print-out-paths -L` rc=0. The contract output was read back: default host `PROBE_ENABLED=0`; probe host `PROBE_ENABLED=1`, `PROBE_TARGETS=1.1.1.1,9.9.9.9`, `USAGE_ALERT_BYTES=5000000000`, capabilities `CAP_NET_ADMIN CAP_NET_RAW`.
- `grep -c "is the CURRENT boot only" AGENTS.md` on disk and at HEAD: 1 and 1; carried by daemon commit `a529bd8f1` (04:37:25).

**NOT verified here:**

- The upstream VM test (`wifi-failover-vm`) was NOT run against the rewritten script. The carrier path is the same code by design, but that is reasoning, not a test result.
- The negative harness (including the 2 legs I added) was NOT run. `nix flake check`, `nix flake check --all-systems --no-build` and any formatter were NOT run in nixos-modules.
- No SystemNix eval was run this session. The lock is untouched, so nothing in SystemNix can see the new options; that is by construction, not by an eval I ran.
- Not executed: the two manual route commands given to the owner as a workaround, `ping` from inside the hardened unit, the `systemd-run --machine=<user>@.host --user` alert hook from inside that unit, and the claim that a device-bound lookup skips other interfaces' default routes (the demoted-route design rests on it).
- Not read: the Mac side (deployed `~/.ssh/config`, Wi-Fi or sleep behaviour, VPN clients), and how this ISP's router behaves during an outage (drops, rejects, or keeps answering).
- Not run: `scripts/session-start-probe.sh` (skipped when the session was a question; still skipped after it turned into implementation).
- Inference, not fact: that the pasted `Broken pipe` lines came from crash reboots. It fits the evidence (the server never cut or reset a session), but no pasted line was tied to a boot.

## 1. What the session found

### 1.1 LAN SSH drops (answered 04:4x)

- LAN SSH has no internet dependency: the connection is by IP, `UseDns no` is set, and `wifi-failover-watch` only swaps the default route.
- The server never cut a session in the whole retained journal. A reset on the client side points at the host vanishing: 7 crash reboots between 11-22 and 11-28, plus one real eno1 carrier loss (11-27 02:36:41 to 05:06:41, 2 h 30 min).
- Keepalive windows: client gives up after 60 s x 3 (nix-ssh-config `modules/home-manager/ssh.nix:231-232,253`; SystemNix `platforms/common/programs/ssh-config.nix:68-69`), server after 300 s x 2 (nix-ssh-config `modules/nixos/ssh.nix:231-232`).
- zellij is installed on both sides and unused: zero sessions, no auto-attach on SSH login.
- Reported, not changed: the keepalive window and a zellij auto-attach were recommended; `docs/todo/monitoring.md:450` still describes the 11-27 event as a 6-minute WAN outage at 05:06.

### 1.2 Hotspot fallback (answered 04:5x)

- Not a fault: a written rule. The daemon fired on cable carrier only (`nixos-modules/modules/wifi-failover/watch.sh:16-18` at `c71453a`, `docs/services/wifi-failover.md:10`), after the earlier probe-based version was retired in September for failing over on two 2-second blips.
- With the ISP down and the link up, the pinned `default via 192.168.1.1 dev eno1` black-holes everything even while the hotspot is connected. Pulling the cable removes carrier, so `192.168.1.150` is gone and the box answers on the hotspot's random Android subnet (`10.72.44.35` on 11-27).
- Of the 7 `FAILOVER` events in the journal, 6 are boot-time carrier initialisations and one is real. The "6 of 7 had no fallback route" reading was discarded before it was sent.
- The standby exists only while the hotspot is on: at 04:5x `Kittyspot` was not visible and `wlan0` was disconnected.

### 1.3 Owner ruling (question tool, 04:5x)

- Add the reachability trigger: **yes** (this reverses the "never ISP-probe-based" rule).
- Data guard: **"Log only + desktop alert every 5 GB"**.

## a) FULLY DONE

| # | What | Evidence | Scope |
| - | ---- | -------- | ----- |
| A1 | Both owner questions diagnosed and answered with live evidence | Sections 1.1 and 1.2; commands in the scope line | Chat only; no config changed for SSH |
| A2 | Lesson recorded: `journalctl -k` is the current boot only | `AGENTS.md:150`, on disk and at HEAD, daemon commit `a529bd8f1`; live A/B in the scope line | SystemNix docs |
| A3 | Watch script builds clean under `writeShellApplication` (shellcheck ran) | `wifi-failover-watch.drv` built inside the contract build, rc=0 at 05:23 | nixos-modules `modules/wifi-failover/watch.sh` |
| A4 | Eval contract holds for two fixture hosts | `wifi-failover-contract` rc=0; output read back (scope line) | nixos-modules `tests/wifi-failover-contract.nix` |
| A5 | README options table names exactly the declared surface; option JSON renders; test wiring intact | `options-readme-drift`, `options-json`, `tests-wiring` rc=0 at 05:26 | nixos-modules |

Nothing here is deployed, pushed, or live.

## b) PARTIALLY DONE

### B1. Reachability trigger in nixos-modules (landed locally, unpushed, behaviour unproven)

**What is in `e3f7804` (5 files, +644/-90):**

- `watch.sh`: opt-in reachability state machine on top of the unchanged carrier trigger. Every `intervalSeconds` it pings each target out of the primary interface (`ping -I <iface>`). When all are silent for `failoverAfterSeconds` and the fallback path answers in the same round, the pinned default is **demoted** (same gateway, metric `demoteMetric`) instead of deleted, so ordinary traffic takes the fallback while device-bound probes keep testing the primary. It is promoted back after `failbackAfterSeconds` of consecutive answers. A pinned route that re-appears while the uplink is dead (a deploy restarts networkd) is evicted again. A daemon start during an outage runs one startup probe and does not re-pin a dead uplink. Fallback traffic is measured (rx+tx from sysfs) per episode and alerted at every `fallbackUsageAlertBytes`; the `alertCommand` hook receives `failover`, `usage`, `restore`, `fallback-lost`. New journal markers: `FAILOVER: uplink unreachable`, `FAILOVER: pinned default route re-appeared`, `RESTORE: uplink reachable`, `HOLD:`, `startup probe:`, `FALLBACK ACTIVE:`, `FALLBACK USAGE:`. The carrier markers `FAILOVER: carrier lost` and `RESTORE: carrier back` are unchanged.
- `default.nix`: 9 new options (`reachabilityCheck.{enable,targets,intervalSeconds,failoverAfterSeconds,failbackAfterSeconds,probeTimeoutSeconds,demoteMetric}`, `fallbackUsageAlertBytes`, `alertCommand`), environment injection, `CAP_NET_RAW` in the bounding set only when the check is enabled, `pkgs.iputils` in runtime inputs, 3 assertions (failover window covers at least two rounds; failback window at least one; demote metric at least 1000). Defaults: 5 s interval, 30 s failover, 120 s failback, targets `1.1.1.1` and `9.9.9.9`, off by default.
- `README.md`: options table and design notes rewritten.
- `tests/wifi-failover-contract.nix`: second fixture host with the check enabled; pins `PROBE_ENABLED`, targets, cadence, hook path and the capability; default host pins `PROBE_ENABLED=0` and no `CAP_NET_RAW`.
- `tests/negative/run.sh`: 2 legs added (`failover-window-too-short`, `demote-metric-too-low`).

**Open:**

- VM test not extended and not run (see C1). The rewrite also touched the carrier path's internals: `del_primary_defaults` now reads routes once into an array, and `add_primary_default` checks for a non-demoted default. Nothing bad is known; nothing is proven.
- Negative harness not run. No formatter run (the contract chain's indentation is off by two columns in places).
- No CHANGELOG, FEATURES or AGENTS.md entry in nixos-modules. The AGENTS.md note there says the VM test "ignores `{pkgs}` as `_`"; it will be wrong once the test takes `pkgs`.
- History: 7 heuristic daemon commits (`534c2c6` 05:08:13 script only, `b290ac7`, `541c975`, `00d1f4b`, `95ff11b`, `5d61bac`, `e3f7804` 05:24:54). I did not commit or amend (harness rule), so the wording is the daemon's. `534c2c6` is eval-valid by reasoning only (old module, new script, `PROBE_ENABLED` defaults to 0).
- Blocker for the rest: push and lock float need the owner.

Effort to finish the upstream half: M (VM legs + runs + formatting + docs).

### B2. SystemNix consumer side (not started, design settled)

Planned: enable the check in `modules/nixos/services/wifi-failover.nix` behind an `options ?` guard so the current lock keeps evaluating, set `fallbackUsageAlertBytes = 5 * 1024^3`, supply a `notify-send` hook through `systemd-run --machine=<user>@.host --user` (the recipe `sev1-escalation.nix:485` and `docs/agents/systemd.md:26` document), then rewrite the runbook doctrine line. Effort: M. Blocker: the lock float (C3).

## c) NOT STARTED

| # | Item | Why not | Priority |
| - | ---- | ------- | -------- |
| C1 | Extend the upstream VM test and run it | The status order arrived before the test work | Critical |
| C2 | Run the negative harness, the formatter, `nix flake check -L` and `--all-systems --no-build` in nixos-modules | Same | High |
| C3 | Push nixos-modules, float the SystemNix lock, verify the rev moved | Needs the owner (push) | Critical |
| C4 | SystemNix wiring (B2), CHANGELOG, script banners that still say "carrier-based" (`scripts/route-health-monitor.sh:3`, `scripts/mptcp-endpoint-manager.sh:3`, `platforms/nixos/system/configuration.nix:1500`) | Depends on C3 for the unguarded part | High |
| C5 | Deploy and verify live | Depends on C4 | Critical |
| C6 | Correct `docs/todo/monitoring.md:450` | Reported in turn 1, never edited | High |
| C7 | SSH keepalive window and zellij auto-attach | Recommended only; owner call | Medium |
| C8 | Harvest of this report's follow-ups into the TODO system | Deliberately not done: see the note under (f) | High |

## d) TOTALLY FUCKED UP

Nothing in production changed this session: no deploy, SystemNix lock untouched, nothing pushed.

| # | Problem | Severity | Root cause | Mitigation |
| - | ------- | -------- | --------- | ---------- |
| D1 | nixos-modules local master carries a rewritten route daemon whose only behavioural test has not run | Blocks push and float; no user impact until then | I changed `watch.sh` before extending and re-running the VM test | Do not push or float until C1 and C2 are green |
| D2 | `534c2c6` landed the new script with the old module as a standalone commit | Low (unpushed, eval-valid by reasoning) | The auto-commit daemon commits whatever is on disk; I did not expect it mid-edit | Owner decides whether to squash or reword before pushing |
| D3 | `docs/todo/monitoring.md:450` misdates the 11-27 outage (pre-existing, found here) | Record accuracy; a "accept as a blip" ruling would rest on wrong evidence | The row was written from alert timing, not the kernel journal | C6 |
| D4 | The "hot standby" only exists while the hotspot is on (pre-existing) | An ISP outage with the hotspot off leaves nothing, and the daemon only journals `HOLD:` | Design: NetworkManager autoconnects to a phone that is not always present | Question 3 |
| D5 | My own time sinks: three syntax round-trips on the contract chain (paren count), one misread of a stale log (a `&&` chain skipped the build and I read the previous log), an `rg` pattern with look-around without `--pcre2`, `hostname -I` on inetutils | Session cost only | Hand-nesting nine `throwIfNot` calls; reading output before checking the command ran | Refactor the chain into a list of checks; check `rc` before reading a log |

## e) WHAT WE SHOULD IMPROVE

### Self-review

1. **What did I forget?** To expect daemon commits mid-edit in the upstream repo. To extend the VM test before touching the script. To content-pin (`git rev-parse` + `git status`) before editing `AGENTS.md` in a tree where three sessions committed that file within an hour (my line survived; I only confirmed that at 05:28). To label the manual `sudo ip route del` workaround as not executed. To tell the owner that a later read found no IPv6 default route on `eno1`, which makes my "if `ip -6 route show default` shows one" caveat moot on this box. To run `session-start-probe.sh` once the session became implementation work.
2. **What is stupid that we do anyway?** The daemon's chunk commits produce unproven intermediate master states in every repo it touches (D2). `AGENTS.md` is a set of very long single-line bullets that parallel sessions edit constantly. A status report must self-harvest its follow-ups while the queue's intake rules (at most 3 new rows a session, close as many as you mint) make that impossible for a session like this one, which closes nothing.
3. **What could I have done better?** Ordered the upstream work test-first. Written the contract as a list of named checks instead of a nested chain. Read exit codes before logs.
4. **What can I still improve?** Everything in (c) and (f). On the code: the probe blocks the 1 s carrier poll for up to about 12 s per round when both paths are dead (2 targets x 3 s, twice); usage is rx+tx combined; IPv6 defaults are removed on failover and not restored; an episode is not remembered across a daemon restart, so each deploy during an outage re-announces "Internet now via wlan0".
5. **Did I lie?** No. Two things I said were plans stated as facts: in the question form I wrote "with VM-test legs" and "update SystemNix's runbook"; neither exists yet. In turn 1 the reboot explanation of `Broken pipe` was presented more firmly than an inference should be.
6. **How can we be less stupid?** Never rewrite a safety daemon without running its test in the same sitting; keep each cross-repo change in one commit; put a list-style contract helper in the collection's test toolbox.
7. **Ghost systems?** Three. (i) `alertCommand` and the `FALLBACK *` markers exist upstream with no consumer until B2 lands and no alerting rule reads them. (ii) zellij is installed on both platforms and used for nothing, while it is the direct answer to the owner's drop complaint. (iii) `scripts/route-health-monitor.sh` and `scripts/mptcp-endpoint-manager.sh` are retired tooling still in the tree (the `[decision]` row at `docs/todo/services.md:1172` covers that).
8. **Scope creep?** Yes. The session went from one SSH question to a cross-repo feature. The feature was approved explicitly; its remaining half (consumer wiring, runbook, CHANGELOG, rows) is open and must be finished or parked on purpose.
9. **Did we remove something useful?** No deletions. One behaviour nuance changed by design: with the check off, nothing else differs; with it on, the pinned route is demoted rather than deleted.
10. **Split brains created?** Yes, for as long as B2 is open: the doctrine now reads "carrier plus opt-in reachability" in the upstream README and "CARRIER-based, never ISP-probe-based" in `docs/services/wifi-failover.md:10` and the three comments named in C4. Also two VM tests pin the same markers (upstream and SystemNix's `tests/test-wifi-failover.nix`); both must be extended together.
11. **Tests?** Eval level is covered (two fixture hosts, 5 new pins, 2 new negative legs defined). Runtime level is not: no VM leg for failover, failback, HOLD, re-appeared route, restart during outage, usage accounting or the hook; nothing tests the SystemNix hook.
12. **Inherited claims re-verified?** Yes for "carrier-based, never probe-based" (source read at `c71453a`), for the iputils bind semantics (source read) and for the `--machine` recipe (read in `sev1-escalation.nix`, not executed). No for the "05:06 to 05:12 WAN outage" in the todo row: it failed re-verification against the kernel journal and is still uncorrected. Not re-verified: the runbook's `linkdown` deletion trap, and that the desktop shell shows notifications sent this way (the window-closeout report notes DMS was down from 11-28 16:26).

### Process and design improvements

| Improvement | Impact | Suggested fix |
| ----------- | ------ | ------------- |
| Test-first for daemon rewrites | Prevents D1 | Extend the VM test in the same change; run it before any other check |
| Collection test helper for contract pins | Removes the paren-count class | A small `lib` function taking an attrset of named checks, or a list |
| Report harvest versus intake cap | Follow-ups rot or the cap is broken | Let report-harvested rows land as library-only `[blocked]` rows outside the 3-row queue cap, or raise the cap for them (owner decision) |
| Daemon chunk commits | Unproven intermediate masters | Owner call; outside this session's reach |

## f) Next tasks

Direct follow-ups of this session are marked **D**; the rest is roadmap fuel from what the session noticed. Rows 1 to 17 are specific enough to harvest; nothing is padded to 50.

| # | Task | Kind | Impact | Effort | Category |
| - | ---- | ---- | ------ | ------ | -------- |
| 1 | **D** Extend the upstream VM test (two network namespaces behind the veth peers stand in for the ISP and the hotspot) with: ISP dead and carrier up so the route is demoted; ordinary traffic rides the fallback; a pinned route re-appears and is evicted; restart during an outage stays demoted; usage marker and hook lines; ISP back so the route is promoted; both paths dead so it holds. Re-proves the carrier path on the new script. | D | Critical | M | Quality |
| 2 | **D** Run `bash tests/negative/run.sh` (first `CASES=wififailover`, then the full set). | D | High | S | Quality |
| 3 | **D** Format nixos-modules, then `nix flake check -L` and `nix flake check --all-systems --no-build`. | D | High | M | Quality |
| 4 | **D** Upstream docs: CHANGELOG `[Unreleased]` entry, `FEATURES.md` row, the AGENTS.md VM-test signature note, glossary terms (demote, promote, fallback episode). | D | Medium | S | Documentation |
| 5 | **D** Push nixos-modules; in SystemNix `nix flake update nixos-modules` and confirm the lock rev left `c71453a`. | D | Critical | S | Feature |
| 6 | **D** SystemNix `modules/nixos/services/wifi-failover.nix`: enable the check behind an `options ?` guard, set the 5 GiB alert cadence, add the desktop alert hook. | D | Critical | M | Feature |
| 7 | **D** Rewrite the doctrine in `docs/services/wifi-failover.md` and the three "carrier-based" comments; add markers, thresholds and the manual switch commands. | D | High | S | Documentation |
| 8 | **D** Extend SystemNix's `tests/test-wifi-failover.nix` with the delegated legs, or record that the upstream VM test owns them. | D | High | M | Quality |
| 9 | **D** Deploy at a quiescent window; verify the unit environment, the `starting uplink reachability check` line, an unchanged `ip route show default`, and one end-to-end desktop alert. | D | Critical | M | Feature |
| 10 | **D** Alert on the new journal markers (a rule for `FAILOVER: uplink unreachable`, `HOLD:`, `FALLBACK USAGE:`). | D | Medium | S | Feature |
| 11 | **D** Correct `docs/todo/monitoring.md:450`: eno1 carrier lost 02:36:41 to 05:06:41 on 11-27 (2 h 30 min); 05:06 to 05:12 is the recovery; annotate the source task report. | D | High | S | Documentation |
| 12 | **D** Decide and do the SSH keepalive window (`serverAliveCountMax` in SystemNix `platforms/common/programs/ssh-config.nix:69` and nix-ssh-config `modules/home-manager/ssh.nix:232`; `ClientAliveCountMax` in nix-ssh-config `modules/nixos/ssh.nix:232`). | D | Medium | S | Feature |
| 13 | **D** zellij on SSH login: auto-attach, or a documented `ssh -t evo-x2 'zellij attach --create main'`. | D | High | S | Feature |
| 14 | **D** Say in the runbook that the standby exists only while the hotspot is on. | D | Medium | S | Documentation |
| 15 | Move the `journalctl -k` lesson into the crash-autopsy recipe in `docs/agents/stability.md` (the routing table sends agents there; `AGENTS.md:150` is the stopgap). | D | Low | S | Documentation |
| 16 | Refactor `tests/wifi-failover-contract.nix` to a list of named checks. | D | Low | S | Quality |
| 17 | Add the README addendum for this report in `docs/status/README.md` when the next closeout runs. | D | Low | S | Documentation |
| 18 | evo-x2 crash reboots (7 in the 7 days to 11-28): the largest single source of the owner's broken pipes; existing stability rows, not re-derived here. | R | Critical | L | Bug |
| 19 | eno1 RTL8125B carrier loss: the existing `[decision]` row now has a 2 h 30 min data point. | R | High | M | Bug |
| 20 | House-level failover (evo-x2 as the router, the 4G CPE plan) so LAN clients keep internet without touching the box. | R | High | L | Feature |
| 21 | Bound the probe's blocking of the carrier poll (background probe or a shorter timeout). | R | Medium | S | Quality |
| 22 | Remember a fallback episode across daemon restarts to avoid repeat alerts. | R | Low | S | Quality |
| 23 | Usage accounting split into rx and tx, plus a textfile metric for `fallback active` and bytes. | R | Medium | S | Feature |
| 24 | IPv6: restore or demote v6 defaults on failover (none exist on this box today). | R | Low | S | Quality |
| 25 | Decision: an "offline, no fallback" desktop alert when the ISP is dead and the hotspot is absent. | R | Medium | S | Feature |
| 26 | Decision: report-harvested rows versus the 3-row intake cap. | R | Medium | S | Process |
| 27 | Check that boot with the hotspot connected does not raise a false "Internet now via wlan0" alert (carrier initialisation at boot). | R | Medium | S | Quality |

**Harvest note.** Section (f) is **deliberately not harvested**: the owner ordered a stop after this report, and this session closes no rows, so minting up to 8 direct rows would break the intake rules (at most 3 new rows a session, close as many as you mint). `docs-gates` freshness will flag this report until the rows land. Drafts in row format, ready for a one-command landing:

- [ ] [blocked:push] **Push the nixos-modules wifi-failover reachability trigger, float the SystemNix lock, then wire the consumer** — upstream `e3f7804` (local, 7 daemon-chunk commits ahead of origin) carries `reachabilityCheck.*`, `fallbackUsageAlertBytes`, `alertCommand`; contract, readme-drift, options-json and tests-wiring are green; VM legs, negative harness and formatter are not run. Order: rows below green, push, `nix flake update nixos-modules`, delegation layer, runbook, deploy. **Source:** this report §f.5 to §f.9
- [ ] [ready] **Extend and run the upstream wifi-failover VM test for the reachability trigger and re-prove the carrier path on the rewritten watch script** — two netns uplinks behind the veth peers; legs: demote on a dead ISP with carrier up, evict a re-appeared pinned route, restart during an outage, usage marker and hook lines, promote on recovery, hold when both paths are dead. **Source:** this report §f.1
- [ ] [ready] **Correct the 2026-11-27 evo-x2 outage row: eno1 carrier was lost 02:36:41 to 05:06:41, not a 6-minute WAN outage at 05:06** — kernel `Link is Down` 02:36:41 and `Link is Up` 05:06:41, keepalived FAULT then MASTER, wifi-failover FAILOVER then RESTORE; annotate the source task report `2026-11-27_05-33`. **Source:** this report §f.11
- [ ] [decision] **Raise the SSH keepalive window and auto-attach zellij on SSH login so short LAN blips stop bouncing sessions** — client gives up after 60 s x 3, server after 300 s x 2; zellij is installed and unused. **Source:** this report §f.12

## g) Questions I can not answer myself

1. **Push and history.** nixos-modules has 7 local heuristic commits (nothing pushed). Do you want them squashed or reworded first, who pushes, and once the VM legs are green do you want me to float the SystemNix lock? I tried: nothing; pushing needs your explicit ask.
2. **"It's not the same IP".** Which address did you mean: the LAN address you SSH to (`192.168.1.150`), or the box's public exit address? I assumed the LAN address; the reachability trigger keeps it stable. A stable public address is a different requirement. I tried: the journal shows the hotspot subnet (`10.72.44.35`), which fits the LAN reading but does not prove it.
3. **No fallback present.** When the ISP is dead and the hotspot is off, do you want a desktop alert (today the daemon only writes a `HOLD:` journal line)? I tried: the runbook and the todo library hold no ruling on it.

## Addendum (2026-11-29 10:3x, continuation session)

Section (f) is accounted for row by row in `docs/status/2026-11-29_10-14_wifi-failover-reachability-trigger-hardened-state-machine-check-green-vm-stopped-at-a-test-bug-upstream-already-pushed-lock-not-floated-status.md`
("Harvest note"). Three items live in `docs/todo/services.md` (push, float,
deploy and verify `[blocked:push]`; journal-marker alerting beyond the
desktop `[decision]`; SSH keepalive window plus zellij `[decision]`); no
queue row was minted. Row 11 of (f) is done (`docs/todo/monitoring.md`
corrected, the source task report annotated). The "deliberately not
harvested" note above is superseded, not rewritten. Its headline is stale in
one respect: nixos-modules `origin/master` moved to `ab98948` at 07:42:51,
so the upstream work is pushed (not by the session that wrote it).
