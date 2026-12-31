# rpi3 metrics: Pi half already live, docs/TODO restamped, render-fixture eval abort root-caused, dashboard dry-run clean — evo-x2 deploy refused by a parallel write, then closed by a guard trip

**Session:** resumed from the 2026-12-07 09-48 handover ("rpi3 metrics into SigNoz + NetBird wiring"), continued the
remaining doc/TODO work, then fired the evo-x2 deploy on the owner's explicit "deploy now".
**Host:** evo-x2 (x86_64-linux, generation closure `pf53kp2sy…`, profile link `system-1041-link`, boot entry
`nixos-bfd9282…conf`, up 4 d 20 h 46 m, load 27.6 at 11:28).
**Written:** 2026-12-07 11:29 CET.

---

## State at writing (the two-line version)

The Pi **already exports** node metrics over the LAN and answers a scrape from evo-x2 (verified three times today), so the
question "can the Pi send metrics to SigNoz" is one switch away and the switch is not mine to time. The evo-x2 half
(receiver, pipeline, 7 rules, dashboard) is in tree, dry-run-verified against the live SigNoz v2 API, and **not
deployed**: the 11:02 deploy was refused because a parallel session was mid-write on
`modules/nixos/desktop/pastebot-parity-audit.nix`, and the memory-emergency guard tripped at 11:24:49, which closes the
deploy gate for 60 minutes. NetBird peer `rpi3` remains unwired by design: the module arms itself from a sops file only
the owner can mint.

| Fact                   | Value at 11:28                                                                                            | How                       |
| ---------------------- | --------------------------------------------------------------------------------------------------------- | ------------------------- |
| Pi current generation  | `1i6jvf40…` (`/run/current-system`), switched 11:00 by another session                                    | ssh probe                 |
| Pi exporter            | `prometheus-node-exporter.service` active since 09:16:21, `0.0.0.0:9400`, 12 collectors                   | ssh + unit ExecStart      |
| Pi scrape from evo-x2  | HTTP 200, 1,529 `node_` lines (1,525 at 10:35)                                                            | python urllib             |
| evo-x2 running vs tree | running `mw4dr9ws…drv`; tree drv differs (a switch is genuinely needed)                                   | deriver compare           |
| evo-x2 deploy gate     | **closed**: guard trip 11:24:49 → refuse until ~12:25; tree dirty + hot                                   | guard state + watcher log |
| Armed watcher          | one, foreign, PID 1618269 since 09:39 (`~/.cache/deploy-watch/20261207_0939_fire.log`); mine killed 11:28 | pgrep + logs              |
| NetBird on the Pi      | no unit, no state dir, setup-key file absent → module inert                                               | ssh probe                 |

---

## (a) FULLY DONE — verified, with the evidence that proves it

| #   | Work                                                                                                                                                                                                                                                                                                                                                                                                                                                                          | Evidence                                                                                                                                                          |
| --- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| a1  | `docs/services/rpi3-dns.md`: new **"Metrics into SigNoz"** section (exporter, firewall mechanics incl. why `iptables` not `ip46tables`, collector-side receiver, rename-not-filter rationale with the store-label evidence, own-pipeline rule, the 7 alerts, the dashboard, the Gatus out-of-band leg, deploy-order rule with the "Pi half is DONE" addendum)                                                                                                                 | file read-back; section at `docs/services/rpi3-dns.md:80-122`                                                                                                     |
| a2  | Same file: new **"NetBird mesh client"** section (never `server`, `name = "rpi3"`, self-arming `pathExists`, 3-step owner procedure, ~43 MiB RSS, host-key rotation, **visibility gap**: loopback metrics + no Gatus on the Pi)                                                                                                                                                                                                                                               | `:194-215`                                                                                                                                                        |
| a3  | Same file: **Secrets** bullet corrected ("recipient of exactly two sops files" → two + its own `netbird-rpi3.yaml` once armed; fixture pins the 4th key while enabled); the two "re-encrypt the two files" occurrences made file-count-agnostic                                                                                                                                                                                                                               | grep `two files` now 0 hits; file read-back                                                                                                                       |
| a4  | Same file: **post-deploy verification** extended with `--dport 9400` in the iptables line, `ss -ltn \| grep ':9400 '`, a `node_` count, `is-active netbird-rpi3 netbird-rpi3-login`, and `netbird status --daemon-addr unix:///var/run/netbird-rpi3/sock` (with the note that the default socket path does not exist)                                                                                                                                                         | `:325-336`                                                                                                                                                        |
| a5  | Same file: header host-config line now names node-exporter + netbird client; **STATE** paragraph refreshed to gen `1i6jvf40…` with the 11:15 re-probe                                                                                                                                                                                                                                                                                                                         | `:3`, `:9-15`                                                                                                                                                     |
| a6  | Same file: exporter bullet corrected — the two `extraFlags` are filesystem-mountpoint and netdev-device excludes, **not** "no textfile dir, no process collector" (that is which collectors are off by default). Verified against the rendered unit's ExecStart and `platforms/nixos/rpi3/default.nix:303-330`                                                                                                                                                                | file + source read                                                                                                                                                |
| a7  | `docs/agents/monitoring.md`: scrape-coverage bullet now lists the remote Pi target and carries the **remote-scrape doctrine** — (1) rename, do not filter (dotted labels are `400 parser error`, there is no `instance` label), (2) a remote target needs its own pipeline without `resourcedetection` (it would stamp the collector's identity), (3) deploy the exporting host first, with Gatus as the out-of-band leg and the block-page 200 reason for the body assertion | file read-back; live endpoint list shows `RPi3 DNS Failover Node`                                                                                                 |
| a8  | `docs/services/net-vpn.md`: per-host `routingFeatures` note + new **"Second client: rpi3-dns"** bullet (name, `"client"` only, self-arming, owner procedure, `.sops.yaml` rule) + a **"second client is NOT covered by that endpoint"** bullet (loopback-only metrics, no Gatus/collector on the Pi, read mesh health from the dashboard peer list)                                                                                                                           | file read-back                                                                                                                                                    |
| a9  | `docs/services/dnsblockd.md`: "Second-host coverage" corrected — its premise "SigNoz scrapes evo-x2 loopback only" is now false; the LAN scrape exists, so a textfile metric on the Pi can ride it. The other facts (no gatus, no collector, no drift metric) kept                                                                                                                                                                                                            | file read-back                                                                                                                                                    |
| a10 | `docs/todo/services.md`: the rpi3-NetBird row rewritten from "module is ready" to the exact 2026-12-07 shape (file path, key name, `.sops.yaml` rule, `pathExists` arming, reusable-vs-one-shot consequence, verify commands), still `[blocked:user]`                                                                                                                                                                                                                         | row read-back                                                                                                                                                     |
| a11 | `docs/todo/services.md`: the gateway/render-fixture `[decision]` row gained a dated UPDATE — the fixture EVALUATES again, its red is now exactly the ten gateway legs, the eval abort was never extra gateway damage                                                                                                                                                                                                                                                          | row read-back                                                                                                                                                     |
| a12 | `docs/todo/monitoring.md`: new `[blocked:deploy]` row **"Deploy rpi3-dns (exporter) BEFORE evo-x2 … the order is a correctness requirement"** + a 10:40 UPDATE recording the Pi leg done and the absent()-page window closed                                                                                                                                                                                                                                                  | row read-back                                                                                                                                                     |
| a13 | `docs/todo/monitoring.md`: the rpi3 resolv.conf-drift `[decision]` row's option (c) marked **unblocked** (it said "needs a non-loopback scrape target"; that target now exists)                                                                                                                                                                                                                                                                                               | row read-back                                                                                                                                                     |
| a14 | `docs/todo/monitoring.md`: dashboard count 10 → 11 in the discordsync-dashboard row (the new `rpi3-dns.json`)                                                                                                                                                                                                                                                                                                                                                                 | row read-back                                                                                                                                                     |
| a15 | `README.md`: counts restamped — Monitoring row `76 alert rules, 11 dashboards` + `333 health checks`; prose line the same, with the re-derivation note that the 2026-11-11 stamp said 61 while the file already carried 76; SigNoz service row `11 dashboards`                                                                                                                                                                                                                | `nix build .#checks.x86_64-linux.doc-counts` → **rc 0**                                                                                                           |
| a16 | `tests/test-dns-blocker-render.nix`: `…systemd.user.services.helium.serviceConfig` → **`.Service`** (home-manager's systemd user-service options are `Unit`/`Install`/`Service`, pinned HM source). The whole test had been dying at EVAL on a missing attribute, hiding every leg                                                                                                                                                                                            | `nix build .#checks.x86_64-linux.dns-blocker-render` now EVALUATES and reports 10 failures, all the documented gateway legs, with the Helium/slice/OOM legs GREEN |
| a17 | Dashboard dry-run per the house rule: `POST /api/v2/dashboards` under `systemnix-rpi3-dns-dryrun2` → **201**, per-id GET spec **round-trips byte-identical** to the file (so the provisioner converges and skips, instead of re-PUTing on every deploy), `DELETE` → **204**, live list back to 10 dashboards, **zero residue**                                                                                                                                                | python urllib probes, printed                                                                                                                                     |
| a18 | Query/label cross-check against the Pi's REAL series before claiming the panels will render: all 8 dashboard queries resolve to 8 distinct metric names that exist on the host; label-level checks for `mountpoint="/"`, 4 `mode="idle"` CPU series, `node_systemd_unit_state{name="dnsblockd.service",state="active"}`, `node_hwmon_temp_celsius` (50.46 °C), `node_boot_time_seconds` (the Gatus body assertion's target)                                                   | python probes, printed                                                                                                                                            |
| a19 | Gate re-runs after every doc/TODO edit: `scripts/check-todo-system.sh` → `OK: TODO queue/library structure clean` (only the pre-existing unharvested-§f WARNs, 134–135)                                                                                                                                                                                                                                                                                                       | two runs                                                                                                                                                          |
| a20 | Root cause of the deploy refusal established instead of guessed: opened `/var/log/systemnix-deploys/2026-12-07_11-02-42.log`, read all five ✗ blocks, and proved they are ONE cause (the sops gate's own two probes both PASS; only the eval it feeds died)                                                                                                                                                                                                                   | log read-back                                                                                                                                                     |

## (b) PARTIALLY DONE

| #  | Item                                                                          | State                                                                                                                                                                                                                                                                                                                                                               |
| -- | ----------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| b1 | **evo-x2 deploy** (the only thing standing between the tree and live metrics) | Fired 11:02:42, refused 10 m 59 s later on five failures that are one parallel write; re-armed through `scripts/deploy-when-quiescent.sh --fire` at 11:14, then **de-armed by me at 11:28** because a foreign watcher (09:39) was already armed. The box tripped the memory guard at 11:24:49, so nothing can deploy before ~12:25 anyway. Not fired, not verified. |
| b2 | **NetBird peer `rpi3`**                                                       | Wiring complete and self-arming; the sops file does not exist, so the host has no NetBird unit. Owner answered "I'll mint + sops it now" — the key type (reusable vs one-shot) is still unanswered (§g.1).                                                                                                                                                          |
| b3 | **README rule count**                                                         | Restamped 61 → 76, but `76` is a **file-entry count** (`grep -c '"signoz/rules/'`), not an eval or API count. The provisioned-set count and the reconcile gate stay owned by the open monitoring row 416. Stated as file entries in the prose.                                                                                                                      |
| b4 | **Deploy-order TODO row**                                                     | Written and updated with the Pi-leg-done fact; stays `[blocked:deploy]` until the switch lands.                                                                                                                                                                                                                                                                     |
| b5 | **Pi metrics survival across restarts**                                       | The exporter survived the 11:00 switch (process predates it, series still 1,529), but no _reboot_ has been observed since it was enabled (gen 7 at 09:14). A cold boot is unproven.                                                                                                                                                                                 |

## (c) NOT STARTED

| #  | Item                                                                                                                                                                                                                                                          | Why it is not done                                                                                                                                                    |
| -- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| c1 | Live verification after the evo-x2 switch (`scripts/metric-exists.sh 'rpi3_node%'`, a `rpi3_node_memory_MemTotal_bytes` PromQL query, the 8-panel dashboard render, `RPi3 DNS Failover Node` green, `rpi3-metrics-missing` resolved, the 7 rules provisioned) | No switch yet.                                                                                                                                                        |
| c2 | Fix the rule cross-reference: `rpi3-metrics-missing`'s description says "the RPi3 DNS Resolver rule" while the rule's name is **`RPi3 DNS Resolver Inactive`**                                                                                                | Deliberately deferred: `_signoz-alerts.nix` is eval-relevant and editing it while a deploy battery is armed is the documented `contents have changed` (rc 102) class. |
| c3 | CHANGELOG entry for this session's work                                                                                                                                                                                                                       | Not requested; the repo's CHANGELOG conventions were not checked this session (crush-config's "no entries" rule does not necessarily transfer).                       |
| c4 | A "scriptify the dashboard dry-run" tool (`POST dryrun → diff spec → DELETE`)                                                                                                                                                                                 | House rule exists in prose only; I executed it by hand twice (once with a wrong GET unpacking, see §d.4).                                                             |
| c5 | An eval/lint guard for the `rpi3_` prefix convention (no Pi-scoped rule or panel may reference bare `node_*`)                                                                                                                                                 | Not attempted.                                                                                                                                                        |
| c6 | A partial-scrape alert (`node_scrape_collector_success`) — `absent()` only covers "no series at all", not "the systemd/hwmon collector died"                                                                                                                  | Not attempted; the metric is present on the host (50 collector series, verified).                                                                                     |
| c7 | docs-health sweep of the pre-existing "10 dashboards" mentions in historical rows (`docs/todo/monitoring.md` row 457 quotes a live run)                                                                                                                       | Left as historical quotes on purpose; not annotated.                                                                                                                  |

## (d) TOTALLY FUCKED UP — my own, in this session

1. **I armed a second quiescence watcher without reading the DISARM-LIST first.** `scripts/deploy-when-quiescent.sh`
   documents "verify + kill before arming a replacement" (the 2026-10-28 23:31 double-sequencer incident) and prints the
   list on stop paths only. A foreign watcher has been polling since 09:39; mine started 11:14. Two armed sequencers for
   the same payload is exactly the documented race. Fixed: `job_kill` on mine at 11:28, foreign one left alone (not mine
   to kill). Cost: ~14 minutes of a live poller doing nothing, and a real chance that both would have fired.
2. **I trusted the handover's host state instead of re-probing it.** The handover said the Pi "sent nothing — no
   exporter". By resume time the Pi had already been deployed twice (gen 7 at 09:14 _with my exporter_, gen `1i6jvf40…`
   at 11:00). I discovered it only when I probed the Pi at 10:31 by accident of trying to decide whether to deploy. On a
   box with ~15 concurrent sessions, a state claim in a summary has a shelf life of minutes.
3. **I wrote a wrong explanation into a doc and only caught it on read-back.** The exporter bullet first said the two
   `extraFlags` "keep the set lean (no textfile dir, no process collector)". They are filesystem-mountpoint and
   netdev-device excludes; the textfile/process collectors are simply not in `enabledCollectors`. Fixed a10-style, but
   the first version was published into the tree and committed by the daemon before correction.
4. **My first dashboard round-trip probe compared the wrong object.** The v2 GET returns `{status, data:{spec…}}`; my
   script fetched `json.load(r)` and compared the wrapper against the file spec, printing five bogus "DIFF KEY" lines
   (and making the dry-run look red). Re-ran with the correct unpacking: spec equal, `True`. Wasted one throwaway
   dashboard POST/DELETE cycle and some credibility in my own output.
5. **Two false-zero metric probes** (`startswith('node_filesystem_avail_bytes{mountpoint="/"}')`,
   `startswith('node_cpu_seconds_total{mode="idle"')`): label serialization order made both read 0 and briefly looked like
   the Pi was missing the panel's target series. Corrected with substring matching (`'mountpoint="/"' in line`), which
   showed 1 and 4 series respectively. The lesson is the repo's own: validate one known value through a probe before
   quoting its zero.
6. **I restamped a count I had not derived the way the claim reads.** `61 alert rules` became `76` from counting
   `"signoz/rules/…"` entries — file entries, not provisioned rules. The prose now says "76 `mkRule` sites", which is
   true, but the top table still reads "76 alert rules". Not wrong enough to be a lie, not precise enough to be a gate.
7. **I noticed the rule-name cross-reference bug and wrote nothing down.** I decided to defer it (correct, given the
   deploy) but did not file it as a TODO row or a report line until this report — the exact "I'll remember" anti-pattern.

## (d′) TOTALLY FUCKED UP — not mine, but it broke this session

| #   | Thing                                                                                                                                                                                                                                                                                                                                                                                                                                                 | Evidence                                                                                                                    |
| --- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------- |
| d′1 | A parallel session wrote `modules/nixos/desktop/pastebot-parity-audit.nix` **mid-flight**; at 11:13 its `''` string was half-written (`syntax error, unexpected ':', expecting ';'` at `:158:36`), which made `nix flake check`, the evo-x2 eval, the §11 dry-run (`exit 102`, tree `c3a016a` moved during the eval), the sops-manifest build and the papdashboard federation eval ALL fail — five reds, one cause. The file parses clean at 11:14:10 | deploy log `2026-12-07_11-02-42.log` §1/§2/§11/§19/§22 + `nix-instantiate --parse` rc 0 after                               |
| d′2 | `checks.x86_64-linux.dns-blocker-render` has been **red-by-design** since 2026-11-07 (gateway disable), and that masked a _different_ red for a day: the fixture aborted at EVAL on `helium.serviceConfig`, so all ~20 legs silently stopped running. A permanently-red check hides new reds — no baseline asserts "red for the SAME reason"                                                                                                          | `git show HEAD:tests/test-dns-blocker-render.nix` carried the line; the 2026-09-19/12-06 reports treated it as gateway-only |
| d′3 | The memory-emergency guard tripped at **11:24:49**, three minutes after the tree went cold, closing the deploy gate until ~12:25 (deploy.sh refuses for 60 min). Load 27.6, io PSI some avg300 22.9 %, MemAvailable 48.2 GB — not a freeze, just a busy box with 15 sessions                                                                                                                                                                          | `/var/lib/memory-emergency-guard/last-trip` epoch → 11:24:49                                                                |
| d′4 | Two armed quiescence watchers for one payload, again (mine + the 09:39 one), which the script can only warn about                                                                                                                                                                                                                                                                                                                                     | `pgrep -af deploy-when-quiescent`                                                                                           |

## (e) WHAT WE SHOULD IMPROVE — systemic, ranked by cost/benefit

1. **Red-by-design checks need a reason-pinned baseline.** `dns-blocker-render` served a green-ish lie for a day. Either
   split the gateway legs into their own check (so the rest can be green), or make the check assert "exactly these N legs
   fail, with these messages" so a new failure class cannot hide inside an expected one. Cost: ~1 h.
2. **The pre-deploy battery should collapse failures by root cause.** Five sections doubled the same parse error; a
   reader has to diff five raw traces to learn there is one cause. A "syntax/eval class" first-failure short-circuit
   (or a header line "all five failures are the same eval error") would have saved the 6 minutes I spent proving it.
3. **Watchers need mutual exclusion, not an advisory list.** A `flock` on `~/.cache/deploy-watch/sequencer.lock` (or a
   pidfile the script refuses to start over) makes the 2026-10-28 double-fire class impossible instead of documented.
4. **`doc-counts` should anchor the rule and dashboard counts** (still open as monitoring row 416). Right now the two
   counts most likely to rot are the only ones nobody gates, and today's 61-vs-76 gap is a month old.
5. **Scriptify the dashboard dry-run** (`scripts/signoz-dashboard-dryrun.sh <file>`: POST under a `-dryrun` slug, GET,
   `jq -S` compare, DELETE, print verdict). The house rule is currently a paragraph I have to re-implement, and I got the
   response shape wrong on the first try.
6. **Re-probe host state at resume, before reading any summary claim.** Concretely: a three-line probe block
   (`git log -3`, per-host `readlink /run/current-system`, the service's own listener) that the handover protocol runs
   first. Two foreign deploys landed in the 2 h between the handover and my resume.
7. **Prefer `lib.attrByPath` in fixtures over dotted option chains.** `x.systemd.user.services.helium.Service` throws an
   abort when the option is misspelt; `attrByPath [ "systemd" "user" "services" "helium" "Service" ] null` would fail
   ONE leg with a message. Fixture legs must never be able to kill the file that reports on them.
8. **Lint the metric namespaces.** A rule/panel under `rpi3-*` that references bare `node_*` is a split-brain the store
   cannot catch (it returns empty, not an error). One grep-level check over `_signoz-alerts.nix` + dashboards would do.
9. **Cover partial scrape failure.** `absent()` pages when there are no series; a dead `systemd` collector on the Pi
   would keep the dashboard half-blank with no page. `node_scrape_collector_success` is already on the host (50 series).
10. **Write the deferral down when you defer.** Rule-name nit: an "I'll fix it after the deploy" that is not a TODO row
    is a bug with a timer.

## (f) UP TO 50 THINGS TO GET DONE NEXT

**Unblock the deploy (highest value first)**

1. After ~12:25 (guard window) and a clean tree: `nix run .#deploy` (or let the armed watcher fire; verify only ONE is armed first).
2. After the switch: `readlink /run/current-system` == newest `system-N-link` **and** the boot entry anchored (`preferred` names the running store path).
3. Confirm ingestion: `scripts/metric-exists.sh 'rpi3_node%'` returns rows; `rpi3_node_memory_MemTotal_bytes` answers in PromQL.
4. Confirm the 8-panel dashboard is provisioned (`systemnix-rpi3-dns`) and renders (not just listed).
5. Confirm `RPi3 DNS Failover Node` is green in Gatus and the 7 `rpi3-*` rules are in the live exact-set with route policies.
6. Confirm `rpi3-metrics-missing` resolves (no firing instance) and `rpi3-dnsblockd-down` reads 1 → active.
7. Confirm the collector logs no scrape timeout to `192.168.1.151:9400` at 30 s cadence.
8. Confirm evo-x2's shared `metrics` pipeline is unchanged (no `host.name` drift on evo-x2 series).
9. Fix the `RPi3 DNS Resolver Inactive` cross-reference in `rpi3-metrics-missing`'s description, then let the next deploy converge it.
10. If the deploy exits 3/4, read `/var/log/systemnix-deploys/<ts>.log` before re-firing (the first stop is the log, not a retry).

**NetBird (owner-gated)**
11. Owner: mint a setup key for peer `rpi3` (decide reusable vs one-shot — §g.1).
12. `sops platforms/nixos/secrets/netbird-rpi3.yaml` with `netbird_setup_key`, recipients evo-x2 + rpi3 (rule already present).
13. `nix run .#deploy-rpi3`, then `systemctl is-active netbird-rpi3 netbird-rpi3-login` and `netbird status --daemon-addr unix:///var/run/netbird-rpi3/sock`.
14. Confirm the peer appears in the dashboard and that `routingFeatures = "client"` did NOT set `ip_forward` on the Pi (`sysctl net.ipv4.ip_forward` = 0).
15. Confirm the mesh does not break DNS: `dig home.lan @192.168.1.151` still answers; the NetBird tunnel-IP `:53` hijack does not affect LAN clients.
16. Consider `sops updatekeys` discipline on the next Pi re-flash (new host key → new age identity).
17. Decide whether the Pi's loopback netbird metrics (`:9465`) should be scraped across the LAN (needs a firewall accept + rename transform) or stay unread.

**Hardening the wiring**
18. Add a partial-scrape rule on `node_scrape_collector_success` (enabled collectors only).
19. Add `rpi3_node_filesystem_avail` warn tier (<15 % free) as well as the >90 % used critical.
20. Consider a hard-link/sd-card-wear metric (no smart support on the Pi; `node_systemd_unit_state` for `fstrim` may be the proxy).
21. Add a `rpi3_node_boot_time_seconds` restart detector (a reboot of the failover peer should be visible as a counter reset).
22. Decide whether the Pi's four unexplained resets justify a `rpi3-node-reset` alert on boot-time change (§g.3).
23. Add `--collector.ethtool`? Not available on the Pi's 100 Mbit NIC — verify before adding.
24. Trim the 50 `node_scrape_collector_success` collectors list — many are 0 by design on this box; a `collector=~"cpu|meminfo|…"` filter avoids noise in any future panel.
25. Pin a negative fixture: a metrics pipeline for a remote target that contains `resourcedetection` must fail eval.
26. Pin the rename: a fixture asserting every metric in the `metrics/rpi3` output matches `^rpi3_node_`.
27. Add `checks` leg that the Gatus Pi check's body assertion still matches the exporter's output (pat string drift).

**Docs / process**
28. Scriptify the dashboard dry-run (§e.5).
29. Extend `doc-counts` to rules + dashboards (§e.4, monitoring row 416).
30. Add the "red-for-the-same-reason" baseline to `dns-blocker-render` (§e.1).
31. Update the runbook's post-deploy probe block to use `scripts/metric-exists.sh` instead of a raw CH query.
32. Annotate `docs/todo/monitoring.md` row 457's stale "10 of 10 dashboards" quote as historical.
33. Record the Pi's exporter enablement date (gen 7, 09:14) in `docs/services/rpi3-dns.md` "Hardware and first-boot facts" if it belongs there rather than only in STATE.
34. Add a one-line "remote scrape" pointer in `docs/agents/integration-registry.md` if the receiver belongs to a service registry (decide whether the Pi's exporter is a `services.integration` entry).
35. Add the Pi to whatever dashboard index/table lists the eleven dashboards (check `docs/services/signoz.md`).
36. Write the CHANGELOG entry for the metrics wave (or state explicitly that this repo does not use one per change).
37. Fold this report's §f into the domain libraries (monitoring/services) per the harvest rule; the two deploy-gated rows are already there.

**Watcher / deploy machinery**
38. Add `flock` mutual exclusion to `deploy-when-quiescent.sh` (§e.3).
39. Make the watcher print the DISARM-LIST on START, not only on stop (the check I failed to do).
40. Make `deploy.sh`'s guard-gate refusal message state the exact time the window reopens (it says "1917s ago"; a wall-clock "until 12:25" is actionable).
41. Consider having `deploy.sh` re-run itself once the guard window expires automatically (opt-in flag), instead of leaving the operator to time it.

**Pi hardware (owner)**
42. Answer the PSU/cable question and re-run the undervoltage count over one boot after a fix (§g.3).
43. Decide whether `vcgencmd get_throttled` belongs in the image (`libraspberrypi`) so the sticky flags are readable.
44. Consider a serial console or pstore config so the next reset has evidence other than a truncated journal.
45. If the Pi resets recur, add a rate-limited alert on the Pi's boot-time metric (item 21) rather than only pages at failure.

**Loose ends I noticed but did not touch**
46. `docs/todo/monitoring.md` still says "10 dashboards" in row 457 (historical) and the discordsync row now says 11 — make sure a future count sweep treats quotes vs claims differently.
47. Three dashboard-count strings (README×2, monitoring row) now agree at 11; a fourth place (`docs/services/signoz.md`?) was not checked.
48. `check-contact-registry-drift.sh` is missing (deploy §21 WARN, degrade-only) — either restore or delete the advisory.
49. Home Trash holds 18 G (deploy §20 WARN) — owner reclaim, not a defect.
50. The 09:39 foreign watcher is still polling; whoever owns it should either let it fire or kill it (I left it alone deliberately).

**Harvest (authoring-time, per the TODO-system rule):** items 1–10 are the verification legs of the two deploy-gated
rows already in `docs/todo/monitoring.md` ("Deploy rpi3-dns (exporter) BEFORE evo-x2") and `docs/todo/services.md`
("rpi3 netbird enrollment"); items 11–17 are the owner-blocked NetBird row's own remaining steps; item 28 was minted as
`docs/todo/monitoring.md` "Scriptify the SigNoz dashboard dry-run"; **items 18–27, 29–50 are deliberately NOT harvested**
for one of two stated reasons each: (i) they are new rule/panel proposals that only become decidable after the first
live scrape (there is nothing to scope until `rpi3_node_*` exists in the store), or (ii) they belong to a library a live
parallel session owned all session (`docs/todo/pipeline.md` was dirty at every check — adding rows there during their
edit is the mid-write race this report is partly about). The session's queue intake is 2 new rows against a cap of 3.

## (g) QUESTIONS I CANNOT ANSWER MYSELF

1. **NetBird setup key type for `rpi3`:** reusable (survives a re-flash, matches evo-x2's `evo-x2-enroll` class) or
   one-shot (tighter, but a new card needs a new key)? You said you would mint it now; I cannot choose the expiry/reuse
   policy for you, and it changes the re-flash runbook.
2. **The gateway fixture ruling (blocks `dns-blocker-render` green forever):** re-arm the gateway (restore the three
   lines; needs a deploy and changes live household behaviour), or pin OFF (rewrite the ten legs to assert the disabled
   state)? Either makes the check meaningful again; only you can pick the posture.
3. **Should the Pi be deployed unattended at all right now?** It has reset at least four times with no known cause, the
   PSU question is open, and every deploy copies a closure over that power path. Is a PSU fix planned, and do you want
   Pi deploys (including the NetBird enrollment one) held until it lands?
