# rpi3-dns: metrics into SigNoz + NetBird enrollment wiring — status & self-review

**Date:** 2026-12-07 09:48
**Session shape:** one owner question with two halves ("Can we make the Pi send metrics to my SigNoz server?" / "Is the Pi
already registered in NetBird — if not it should!"). Both answered from the live host, then implemented, then verified.
Nothing deployed. No commit of my own: the auto-commit daemon swept every file (see §e.1).

---

## 0. The two answers, in one line each

1. **Metrics:** the Pi sent none — no exporter, nothing scraped, nothing in ClickHouse. It now runs a trimmed
   `node_exporter` on the LAN and evo-x2's collector pulls it, renaming every series to `rpi3_node_*`, with its own
   pipeline, 7 alert rules and a dashboard. In tree, not deployed.
2. **NetBird:** the Pi is **not** enrolled (no client in its host config, no `netbird` binary or unit on the host;
   evo-x2's daemon reports exactly two connected peers). The client, its own sops file rule and a `routingFeatures`
   option are in tree and fail-closed: the day the encrypted setup key exists, the next `deploy-rpi3` enrols it.

---

## a) FULLY DONE

| #   | Item                                                                   | Evidence                                                                                                                                                                                                                                                                                                                                                                                                                 |
| --- | ---------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| a1  | **Live diagnosis of the Pi**                                           | `ssh root@192.168.1.151`: listeners are `127.0.0.1:9090` (dnsblockd stats), `192.168.1.151:80/443` (block page), `22`, `53` only; `ls /var/lib \| grep netbird` empty; no `node_exporter`/`netbird` units; MemTotal 906856 kB, MemAvailable 223624 kB, `/` 17 % used (ext4, 30 G), 4 cores, load 1.50                                                                                                                    |
| a2  | **Live diagnosis of evo-x2's mesh**                                    | `journalctl -u netbird-evox2` shows exactly two connected peer keys; `netbird status` over the daemon socket answers "not allowed to use the NetBird daemon" (socket is `netbird-evox2`-owned), so peer _names_ are not proven — only the count                                                                                                                                                                          |
| a3  | **Collector store-truth probe that decided the design**                | ClickHouse `distributed_time_series_v4` labels for `node_memory_MemTotal_bytes` / `node_cpu_seconds_total`: `host.name`, `service.instance.id`, `service.name`, `server.port` — **no `instance` label**, all dotted. Matches monitoring.md's "PromQL cannot match dotted keys", which kills every host-filter idea and forces the rename                                                                                 |
| a4  | **Processor/pipeline proven against the pinned binary before landing** | Throwaway collector config fed a stand-in "remote" target (evo-x2's own `/metrics` served on 127.0.0.1:9541): 28,072 lines of `rpi3_node_*`, resource `host.name=rpi3-dns.home.lan`, `host.arch=arm64`, `service.name=node-exporter-rpi3`, `service.instance.id=127.0.0.1:9541`. Also learned the pinned build deprecates `metricstransform` → used **`metrics_transform`**                                              |
| a5  | **Pi exporter**                                                        | `platforms/nixos/rpi3/default.nix`: `services.prometheus.exporters.node` on `ports.signoz-node-exporter` (9400), `listenAddress 0.0.0.0`, 12 trimmed collectors (no btrfs/xfs/zfs/mdadm/nvme/textfile; `hwmon` kept for SoC temp), `openFirewall = false`                                                                                                                                                                |
| a6  | **Firewall, LAN-scoped, iptables**                                     | Rendered `extraCommands` verified: `iptables -w -A nixos-fw -s 192.168.1.0/24 -p tcp --dport 9400 -j nixos-fw-accept`, before the final refuse rule. Deliberately `iptables`, not `ip46tables`: an IPv4 source in an ip6tables rule aborts the firewall script under `set -e`. `networking.firewall.extraInputRules` does **not** exist with the iptables backend (nftables-only option) — checked in the pinned nixpkgs |
| a7  | **Collector side**                                                     | `modules/nixos/services/signoz.nix`: `piNodeExporterTarget` (gated on `config.networking.local.piIP or null`), receiver `prometheus/rpi3`, processors `metrics_transform/rpi3` (`^node_(.+)$` → `rpi3_node_$${1}`) + `resource/rpi3`, pipeline `metrics/rpi3` (no `resourcedetection` — it would stamp evo-x2's identity onto a remote target). Shared `metrics` pipeline untouched                                      |
| a8  | **Rendered collector config verified**                                 | The real `environment.etc."signoz/collector.yaml".text` contains all four pieces plus `"targets":["192.168.1.151:9400"]`; the shared pipeline's receiver/processor lists are byte-identical to before                                                                                                                                                                                                                    |
| a9  | **7 Pi alert rules**                                                   | `_signoz-alerts.nix`: Metrics Missing (`absent(rpi3_node_memory_MemTotal_bytes)`), Disk >90 %, Memory >90 %, ZRAM >80 %, SoC >80 °C, `dnsblockd` inactive, any failed unit. Each carries the _why_ and the check to run                                                                                                                                                                                                  |
| a10 | **Dashboard**                                                          | New `dashboards/rpi3-dns.json` (8 panels: 4 number tiles + 4 time series, rows span all 12 columns, `percent`/`celsius` units, spanGaps 15m), registered in the provisioner list                                                                                                                                                                                                                                         |
| a11 | **Gatus out-of-band check**                                            | `gatus-config.nix` `dnsFailoverChecks`: `http://192.168.1.151:9400/metrics`, `[BODY] == pat(*node_boot_time_seconds*)` — survives a ClickHouse/collector outage, which the SigNoz rules cannot                                                                                                                                                                                                                           |
| a12 | **NetBird module made genuinely multi-host**                           | `netbird.nix`: `routingFeatures` (enum none/client/server/both, default `both` = evo-x2 unchanged) and `setupKey.{sopsFile,key}` so a second client never consumes evo-x2's key file                                                                                                                                                                                                                                     |
| a13 | **NetBird host wiring, fail-closed**                                   | `systems/rpi3-dns.nix` imports `nixosModules.netbird`; `platforms/nixos/rpi3/default.nix` sets `enable = builtins.pathExists ../secrets/netbird-rpi3.yaml`, `name = "rpi3"`, `routingFeatures = "client"`. Verified: `enable=false`, **no** `netbird_setup_key` secret declared on the Pi today (so no eval or activation failure)                                                                                       |
| a14 | **sops creation rule**                                                 | `.sops.yaml`: `^platforms/nixos/secrets/netbird-rpi3\.yaml$` → evo-x2 + rpi3, placed **before** the generic single-recipient rule (first match wins); the "recipient of nothing else" comment corrected                                                                                                                                                                                                                  |
| a15 | **Fixture taught the 4th secret**                                      | `tests/test-dns-blocker-render.nix` secret-set leg now accepts `netbird_setup_key` **only** while `services.netbird-client.enable` is true, so the owner's key file cannot turn `nix flake check` red later                                                                                                                                                                                                              |
| a16 | **Eval verification**                                                  | `nix eval … rpi3-dns.system.build.toplevel.drvPath` → OK (1m18s); `… evo-x2.system.build.toplevel.drvPath` → OK (1m15s, assertions included)                                                                                                                                                                                                                                                                             |
| a17 | **Formatting**                                                         | `nixfmt 1.5.0` (the exact binary the pinned treefmt config calls, `/nix/store/1y0g9ijr…-nixfmt-1.5.0`) `--check` clean on all six Nix files. `nix fmt` itself is unusable right now — see §d.2                                                                                                                                                                                                                           |
| a18 | **Repo lint**                                                          | `checks.x86_64-linux.signoz-query-lint` green, twice (also after the concurrent 02:52/08:16 edits to `signoz.nix` / `gatus-config.nix`)                                                                                                                                                                                                                                                                                  |
| a19 | **Live PromQL cross-check**                                            | All 9 new queries answer **200** on `POST :8080/api/v5/query_range` (the strict-parser class that killed two ai-meter drafts). `absent(rpi3_node_memory_MemTotal_bytes)` returns **1 series** today — the rule will fire until the Pi exports (see §f.2 deploy order)                                                                                                                                                    |
| a20 | **Cleanup**                                                            | Throwaway probe dir + temp expressions trashed, stand-in HTTP server killed; no `result` symlink left, no stray files in the tree                                                                                                                                                                                                                                                                                        |

## b) PARTIALLY DONE

| #  | Item                                    | What is missing                                                                                                                                                                   |
| -- | --------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| b1 | **Runbook** `docs/services/rpi3-dns.md` | Not updated: no "Metrics into SigNoz" section, no NetBird section, and the **Secrets** bullet still says the Pi is a recipient of "exactly two sops files" (now two-or-three)     |
| b2 | **`docs/agents/monitoring.md`**         | The scrape-coverage bullet does not mention the first remote scrape, the `rpi3_node_*` prefix, or the "remote target ⇒ own pipeline" rule                                         |
| b3 | **`docs/services/net-vpn.md`**          | Still says the next client "enrols by setting name + its own sops key"; the options and the `.sops.yaml` rule now exist, so the sentence understates the state and the owner step |
| b4 | **TODO accounting**                     | No rows added: NetBird setup key (`[blocked:user]`), deploy order (`[blocked:deploy]`), and the deploy of both hosts                                                              |
| b5 | **Deployment**                          | Nothing deployed. The Pi's exporter does not run; evo-x2 still runs the old collector. Everything above is tree-only                                                              |
| b6 | **NetBird enrollment**                  | Blocked on a secret only the owner can mint (dashboard setup key). Auto-arms on file presence, so no code step remains                                                            |
| b7 | **Post-deploy freshness**               | `scripts/post-deploy-check.sh` has no leg proving the Pi's scrape is fresh; the SigNoz `absent()` rule is the only freshness signal so far                                        |

## c) NOT STARTED

- Pi dashboard screenshot / headless render verification (the house rule "render a kept copy before the first PUT").
- Pi NetBird metrics scrape (its loopback `:9465` is unconsumed; the management-connected gauge would be the useful one).
- Scrape-freshness leg for the Pi in `post-deploy-check.sh`.
- `signoz-coverage`-style registration for a _scraped, non-OTLP_ host (the coverage module is trace-driven; the Pi sends no spans and never will at 886 MiB).

## d) TOTALLY FUCKED UP

1. **Two hours of my work rode heuristic daemon commits, unamended.** `97e5d63b2` (01:29) carried 7 of my 9 files,
   `d92d63136` (02:52) `signoz.nix`, `c75d115e4` (08:16) `gatus-config.nix`, `1a96f3179` (09:33) the test file. Nothing
   is lost (every marker is present in `HEAD` and in the working tree), but the messages say "auto-commit N changed
   file(s)" and three of those commits mix in other sessions' work. Repairing them now means rewriting commits that
   parallel sessions have built on — I did not touch them. **This is the session's main process failure: I verified the
   content and never verified the history.**
2. **`nix fmt` is unusable on this tree** — treefmt aborts with an eval error inside `media-atlas.nix` (another session's
   in-flight work), so the sanctioned whole-tree formatter cannot run. I used the _same pinned nixfmt binary_ on the six
   files individually; that is equivalent for `.nix` files but it is not `nix fmt`.
3. **`checks.x86_64-linux.dns-blocker-render` is RED and my check run is what surfaced it** (12 min, rc=1):
   `tests/test-dns-blocker-render.nix:793` reads
   `home-manager.users.<user>.systemd.user.services.helium.serviceConfig` — home-manager's service option is
   `{ Unit, Install, Service }`, there is **no `serviceConfig`** (read from the pinned HM source). The leg therefore never
   passed; it is not my change (`git diff` on that file is empty and `git show HEAD:` carries the identical line), it is
   the 2026-12-06 "labwc + memory-capped Helium, in tree, not deployed" work landing red. **Consequence:** I cannot use
   that check as a green gate for my own edit to the same file, and the tree's CI was already 5/5 red at session start.
4. **I trusted `nix eval .#…etc."signoz/collector.yaml".text` once and got an empty file** (the attribute path with a
   slash/.json name does not survive the CLI form). Re-rendered through a Nix expression file instead. Minor, but an
   empty read nearly became "the config has no rpi3 block".

## e) WHAT WE SHOULD IMPROVE

1. **Commit discipline in this repo is broken by construction.** The daemon commits within minutes and sweeps other
   sessions' files; "amend-forward" is only possible while your commit is HEAD. Either the daemon needs a
   `paths = mine` commit path for agent sessions, or AGENTS.md should say plainly: verify content, accept the heuristic
   message, and stop pretending amend-forward is available under 15 parallel commits.
2. **A red in-tree selftest is invisible until someone runs the whole check.** `dns-blocker-render`'s broken leg sat in
   HEAD since 2026-12-06 while `nix flake check` fails for other reasons (media-atlas eval, private-input fetches). The
   house already answered this once: crash-class contracts belong in `config.assertions` (eval, every toplevel) rather
   than in a check nobody runs. The same reasoning applies to any leg that pins an option _path_.
3. **Remote node exporters need a written doctrine**, not one carefully commented module: prefix the series, give it its
   own pipeline, set the resource explicitly, and never let `resourcedetection` see a remote target. Today that lives in
   three long comments in `signoz.nix`.
4. **Prefer proving a processor with the pinned binary over reading its README.** The `metricstransform` →
   `metrics_transform` deprecation, the `$${1}` escaping, and the `resourcedetection` mislabel were all settled in one
   throwaway run, not by reasoning.
5. **Deploy-order becomes a correctness requirement once an `absent()` rule exists.** Nothing in the repo encodes "the Pi
   must deploy before evo-x2"; it is a comment and a TODO row at best.

## f) NEXT — up to 50 concrete things

1. Deploy the Pi (`nix run .#deploy-rpi3`) **first** — verify `ss -ltn` shows `.151:9400` and `node_boot_time_seconds` is served.
2. Deploy evo-x2 (`nix run .#deploy`) — the collector then scrapes the Pi.
3. Update `docs/services/rpi3-dns.md`: metrics section (port, prefix, rules, dashboard), NetBird section (owner step), and fix the "exactly two sops files" bullet.
4. Update `docs/agents/monitoring.md`: remote-scrape doctrine + the `rpi3_node_*` naming + "Gatus is the out-of-band leg".
5. Update `docs/services/net-vpn.md`: options, per-instance sops file, `.sops.yaml` rule, what remains owner-only.
6. Add the `[blocked:user]` row (NetBird setup key for peer `rpi3`) to `docs/todo/services.md` with a **Source:** pointer.
7. Add the `[blocked:deploy]` row (Pi-then-evo-x2 order) to `docs/todo/monitoring.md`.
8. Fix `tests/test-dns-blocker-render.nix:793` (`.serviceConfig` → `.Service`) — but coordinate: another session owns that file's helium work.
9. Prove the fixed leg by running `nix build .#checks.x86_64-linux.dns-blocker-render`.
10. Render `rpi3-dns.json` headless before the first PUT (house rule) and compare tiles/units.
11. Add the Pi's netbird `:9465` to the collector (second remote target, same prefix discipline: `rpi3_netbird_*`).
12. Add a `post-deploy-check.sh` leg: `rpi3_node_memory_MemTotal_bytes` present and < 5 min old in ClickHouse.
13. Check `node_exporter`'s `systemd` collector actually works on the Pi (dbus access as the exporter user) after deploy.
14. Watch the Pi's RSS after the exporter lands: 82.3 MiB on evo-x2 with the full set; expect ~40 MiB trimmed, against 223 MiB free.
15. Decide whether the Pi's `swap` rule threshold (80 % of a 442 MiB zram pool) is noise on a 886 MiB box.
16. Consider a Pi "uptime reset" signal: `rpi3_node_boot_time_seconds` changing is the only metric-visible trace of the unexplained resets — an alert on "boot time newer than 6 h" would page on every crash.
17. Add `system_health`-style textfile collection on the Pi? (No — 886 MiB; keep it to node_exporter.)
18. Decide whether the Pi's disk rule should be 90 % (30 G card, `nix-collect-garbage -d` is the lever) or 85 %.
19. Add the Pi to `docs/agents/integration-registry.md`'s "not an integration entry" note so nobody wonders why it has no tile.
20. Reconsider the `RPi3 Metrics Missing` rule's initial page (it will fire the moment evo-x2 deploys, until the Pi's exporter is up): could be `disabled` until a `last_verified` date, matching the coverage-registry expiry idea.
21. Fix `signoz-coverage`'s static-claim class (already queued) so "wiring works" claims expire.
22. Replace the daemon-swept commit messages for my 9 files with a proper commit — only if the owner accepts a rebase of unpushed history.
23. Check whether the Pi's `networking.firewall.extraCommands` survives a future switch to nftables (would need `extraInputRules`).
24. Verify the Pi's exporter user can read `/proc/1/...` for the `systemd` collector under `hidepid` (not set here, but worth a line in the runbook).
25. Add a negative-test leg for the new `.sops.yaml` rule ordering (a rule reorder would silently narrow the Pi's recipients).
26. Add an eval assertion that `services.netbird-client.setupKey.sopsFile` on the Pi never equals evo-x2's file (the exact mistake the option exists to prevent).
27. Document the RAM arithmetic of NetBird on the Pi (42.6 MiB measured on evo-x2) in the runbook.
28. Decide whether the Pi should be a NetBird **routing peer** later (it is not, on purpose: `routingFeatures = "client"`).
29. Re-measure netbird RSS on the Pi after enrollment; 886 MiB with a desktop is tight.
30. Add `rpi3_node_*` to `scripts/metric-sweep.sh`'s expected-absent list until the Pi deploys (otherwise a sweep after a deploy would flag them? no — absent list is for deliberate phantoms; check it).
31. Consider a `rpi3-dns` VM/eval fixture leg pinning prefix + pipeline shape (the class that broke silently in other repos).
32. Re-check `piIP` gating: `config.networking.local.piIP or null` in two modules; if a VM test ever declares `networking.local` without `piIP`, both silently disable — assert instead of silently skip.
33. Add the Pi's host key rotation note next to the netbird setup key step (a re-flashed card mints a new age key → `sops updatekeys`).
34. Decide the alert severity of "RPi3 Disk Usage": the SD card is the single point of failure for the failover role.
35. Add `keepalived` state scraping for the Pi (its VRRP priority/state is invisible today; textfile or exporter collector?).
36. Add a Gatus check for the Pi's **dnsblockd**, not just the exporter — both ports are `.151:80/443`, `[STATUS] == 200` is satisfied by the block page, so this needs the stats listener moved or a shared-secret probe; decide.
37. Clean `/data/docker` (unrelated, owner-gated, 15.5 GB) — still open.
38. Fix CI (5/5 red): private-input PAT + the two live keys in history — the owner step blocking every gate.
39. Make `nix fmt` usable again (fix or revert the concurrent `media-atlas.nix` eval error).
40. Re-run `nix flake check --no-build --all-systems` once the tree is quiet and confirm only the pre-existing reds remain.
41. Add the Pi to `docs/status/README.md`'s live-report table only if this report is archived later (not now).
42. Decide whether the Pi's dashboard belongs in the overview or standalone (currently standalone).
43. Consider threshold tiles for the Pi dashboard (temps > 80 °C red) — the lint has unit/threshold rules, worth using.
44. Verify the panel titles render (3-wide tiles, ≤ 22 chars at 1500 px): "CPU % per core", "ZRAM Swap %" are the long ones.
45. Add `rpi3_node_*` rules to the "absence-proof `(X > N) or absent(X)`" pattern where a threshold matters (memory/swap/disk currently have a _separate_ write to the Missing rule — confirm that is enough for a reviewer).
46. Revisit exporting the Pi's `vcgencmd get_throttled` (undervoltage bits) — node_exporter cannot; a 5-line textfile collector could, but the Pi has no textfile dir today.
47. Record the collector memory cost of a second scrape target (small, but the collector has a 1G `MemoryMax`).
48. Decide whether remote scrapes should be `scrape_timeout` 20s or inherit 25s (I chose 20s for a 100 Mbit link — unproven).
49. Add the Pi to the next `session-start-probe.sh` sweep? (it only reads evo-x2 today).
50. Write the missing "remote host metrics" section into `docs/services/signoz.md` once the shape settles.

## g) QUESTIONS I CANNOT ANSWER MYSELF

1. **NetBird setup key:** create a key for peer `rpi3` in the dashboard (reusable, or one-shot?) — and is the Pi's
   enrollment wanted _now_, or only after the `.53` failover drill proves the resolver role?
2. **Deploy window / order:** is it acceptable to deploy the Pi and then evo-x2 in one go, knowing `RPi3 Metrics Missing`
   pages between the two deploys (and stays red if only evo-x2 is deployed)? Or should that rule ship disabled and be
   enabled after the Pi's exporter is proven?
3. **Known-noise posture:** the Pi has reset at least four times with no known cause (PSU suspected) and has no
   undervoltage telemetry. Do you want the Pi's critical rules live now (they will page on real resets, which is honest)
   or muted until the power question is settled?

---

**Files touched (all committed by the daemon, not by me):** `.sops.yaml`,
`modules/nixos/services/netbird.nix`, `modules/nixos/services/signoz.nix`, `modules/nixos/services/_signoz-alerts.nix`,
`modules/nixos/services/gatus-config.nix`, `modules/nixos/services/dashboards/rpi3-dns.json`,
`platforms/nixos/rpi3/default.nix`, `systems/rpi3-dns.nix`, `tests/test-dns-blocker-render.nix`.
**Not mine, present in the working tree:** `FEATURES.md`, `TODO_LIST.md`, `docs/todo/pipeline.md`,
`docs/todo/storage.md`, `modules/nixos/services/pim-sync.nix`, `scripts/audit-textfile-tmp.sh`,
`docs/planning/2026-12-07_09-41_SUPERB-nix-native-domain-layout-one-gate-set.md` (a concurrent session's work).

---

**Status:** feature complete in tree and verified at eval/format/lint/live-query level; **nothing deployed, docs and TODO
accounting outstanding, one pre-existing red check (`dns-blocker-render`) proven not to be mine.**
