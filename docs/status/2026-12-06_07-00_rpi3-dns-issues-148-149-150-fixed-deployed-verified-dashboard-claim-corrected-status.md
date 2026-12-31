# rpi3-dns: #148 #149 #150 fixed, deployed and verified; the dashboard claim of the 18:06 report was wrong — status and self-review

**Written:** 2026-12-06 07:00 CET (date run 06:59:41) on evo-x2, boot `9d597963`. Same session as
`docs/status/2026-12-05_18-06_rpi3-dns-issues-148-149-150-triaged-live-issue-149-premise-false-pi-dashboard-public-nothing-edited-status-self-review.md`,
resumed 2026-12-06 05:02 after "resume".
**Ask:** "fix all PI3 related issues", then "Keep going until everything works and you think you did a great job".
**Report describes HEAD:** `21aa55f09` (the daemon commit that carries the change, 05:58:55); master moved on to
`239191a99` by the date run, none of it Pi config.

## Verdict

- **#148 is fixed and live.** Generation 6 on the Pi. The dns-blocker module opens `blockPort` and `blockTLSPort` itself
  (`services.dns-blocker.openFirewall`, default on). `nixos-fw` accepts tcp 80 and 443. From evo-x2, a LAN client,
  `GET http://192.168.1.151/` with `Host: doubleclick.net` returns the block page, over TLS as well.
- **#149 is closed as not planned.** Its premise is wrong: `zero_ip` is the ADDRESS answer (`dig` returns
  `192.168.1.151`), so the listener is in use. The module now says so, and a warning fires under `nxdomain`.
- **#150 is fixed and live.** `pkgs.glow` is declared, the system profile serves 3.0.0, and the imperative install
  was removed from root's profile on the Pi.
- **The 18:06 report's security claim was wrong and is corrected in place.** Opening 80/443 exposes the block page
  only. The dashboard and admin API sit on the loopback stats listener. No dashboard credential was built.
- **One finding stands and is filed for an owner decision:** the Pi's stats listener has no credential, so any local
  user of that host can read its DNS query history and drive its admin API (`docs/todo/services.md`, `[decision]`).

## The corrected claim

The 18:06 report read status codes on `http://192.168.1.151<path>`: 200 for `/dashboard`, `/stats` and
`/api/dashboard-data`, and concluded the LAN-facing listener serves an unauthenticated dashboard.

Wrong. That listener returns 200 with the block-page HTML for every path. Read by body on the Pi, 2026-12-05 18:5x:

| Listener           | Path                                                                               | Title                            |
| ------------------ | ---------------------------------------------------------------------------------- | -------------------------------- |
| `192.168.1.151:80` | `/` (Host `doubleclick.net`)                                                       | Domain Blocked · doubleclick.net |
| `192.168.1.151:80` | `/dashboard`, `/stats`, `/api/dashboard-data`, `/api/allowlist`, `/does-not-exist` | Domain Blocked · 192.168.1.151   |
| `127.0.0.1:9090`   | `/dashboard`                                                                       | dnsblockd Dashboard              |
| `127.0.0.1:9090`   | `/stats`, `/api/dashboard-data`, `/api/allowlist`                                  | JSON, 200, no credential         |

Source agrees: upstream has two routers. `blockRouter()` registers `GET /{$}`, four `/api/*` form endpoints and the
catch-all (`internal/server/handlers.go:356-378`); `statsRouter()` carries the dashboard and the admin API behind
`requireAuth`. `startHTTP` and `startHTTPS` get the block handler, `startStats` binds `StatsAddr`
(`internal/server/server.go:1529-1563`, `:1869`), and this module pins `stats_addr = "127.0.0.1"`. Checkout read:
`/home/lars/projects/dnsblockd` at `76a54451`, read only.

So the token design of the 18:06 §f (items 3, 4, 9 and half of 7) answered a problem that does not exist on that
listener. It was not built.

## What changed (`21aa55f09`)

| File                                                                                 | Change                                                                                                                                                                                                                                                                                    |
| ------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `modules/nixos/services/dns-blocker.nix`                                             | `openFirewall` option (default `true`) adding `blockPort`/`blockTLSPort` to `networking.firewall.allowedTCPPorts`; truthful `blockPort`, `blockTLSPort` and `dnsBlockResponse` descriptions; header names the two listeners and the authoritative answer mode; a warning under `nxdomain` |
| `platforms/nixos/rpi3/default.nix`                                                   | `pkgs.glow`; `dnsBlockResponse = "zero_ip"` written out with a comment on what `.151:80/443` serves                                                                                                                                                                                       |
| `flake/parts/checks/dnsblockd-guards.nix`                                            | New green check `dnsblockd-block-listener`: five eval legs and three asserts on the real evo-x2 render                                                                                                                                                                                    |
| `tests/test-dns-blocker-render.nix`                                                  | Pointer only: the new legs live in the green check because this fixture is red on purpose                                                                                                                                                                                                 |
| `scripts/rpi3-deploy.sh`                                                             | Post-switch probe: both block ports in `nixos-fw`, and a block page fetched from the listener's own address                                                                                                                                                                               |
| `docs/services/rpi3-dns.md`, `docs/services/dnsblockd.md`, `docs/DOMAIN_LANGUAGE.md` | Listener facts, the retired token stanza corrected, terms Block-IP mode / Block-page listener / Stats listener                                                                                                                                                                            |
| `docs/todo/upstream.md`, `docs/todo/services.md`                                     | One row each: upstream F67 wording; the Pi's credential-less stats listener (owner decision)                                                                                                                                                                                              |

Why the legs went into a new check: `checks.dns-blocker-render` is red on purpose since 2026-11-07 (the gateway
tripwire, decision row in `docs/todo/services.md`). Built in the worktree it fails with exactly its ten documented
gateway and decrypt legs. A leg inside it enforces nothing.

## Proof

All in detached worktrees under `~/.cache/rpi3-issues/`, never in the shared tree.

| Proof                                                                                     | Result                                                                                                                                                                                                           |
| ----------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `nix build .#checks.x86_64-linux.dns-block-listener`                                      | rc 0, on `d3ab3b7ec` + patch and again on `040f6b14f` + patch (2m14)                                                                                                                                             |
| Five mutations of the module, one per leg                                                 | Each fails the check with its own message and no other: firewall line removed, warning removed, `listen_addr` moved, option made a phantom, an extra port added. Logs `~/.cache/rpi3-issues/logs/neg-N1..N5.log` |
| `nix run .#deploy-rpi3 -- --help`                                                         | rc 0; the app is a `writeShellApplication`, so shellcheck ran at build                                                                                                                                           |
| `nix eval .#nixosConfigurations.rpi3-dns…toplevel.drvPath`                                | rc 0 (`am07ppyw…`, on `d3ab3b7ec` + patch)                                                                                                                                                                       |
| `nix build --dry-run …rpi3-dns…toplevel` (deploy worktree, `21aa55f09`)                   | 15 derivations to build, one path to fetch (`glow-3.0.0`, the store path already on the Pi), 25 s                                                                                                                |
| `nix fmt -- --fail-on-change` on the five Nix and shell files                             | rc 0; no em dash in the added code                                                                                                                                                                               |
| `scripts/check-todo-system.sh`, `audit-shell-nullglob.sh`, `audit-serviceconfig-merge.sh` | rc 0 each; structure clean                                                                                                                                                                                       |

**Not verified:**

- The evo-x2 toplevel with this change. Its evaluation fails at HEAD for a reason outside this change:
  `buildcache: build-cache-bound daemon(s) missing from services.buildcache.recoveryRestartUnits … projects-management-automation`
  (12m13 with `--impure`). The module's effect on evo-x2 is proven at the option level only: the check reads its
  firewall list with and without the opening and its rendered dnsblockd config.
- The evo-x2 toplevel on a tree without this change. The assertion names PMA and buildcache; the tree carried both
  commits hours old. Not run a second time.
- Pure evaluation of anything that forces `crm-server`: it dies on an unfree `kith-crm` since the 18:00 lock float.
  The render check built only with `--impure`. Cause and fix belong to the session on that float.
- Which boot entry the Pi would use. `/run/booted-system` is still generation 2; current is 6.
- The block page on a device that does not trust the dnsblockd CA. evo-x2 does (`Verify return code: 0`).
- CI. 4 of 9 workflows green at session start; a red workflow is not a gate.

## Deploy and live verification

`nix run .#deploy-rpi3 -- switch` from a detached worktree at `21aa55f09`, 06:35:50 to 06:45:08, rc 0. Log:
`~/.cache/rpi3-issues/logs/deploy-switch.log`.

- The switch reloaded `dbus-broker.service` and `firewall.service`, stopped and started `polkit.service`. It did not
  touch dnsblockd: `MainPID 597`, `since 2026-12-05 14:14:54`, the same process as before.
- The new probe lines, from the deploy itself: `block ports 2 of 2 accepted by nixos-fw (80, 443)` and
  `block page HTTP/1.0 200 OK`.
- Generation 6 (`gfp0n6jr…`) is `/run/current-system` and the newest profile generation (`system-6-link`).

From evo-x2, a LAN client, 06:47 to 06:53:

| Request                                          | Answer                                                                    |
| ------------------------------------------------ | ------------------------------------------------------------------------- |
| `http://192.168.1.151/`, Host `doubleclick.net`  | `HTTP/1.0 200 OK`, 91,942 bytes, title `Domain Blocked · doubleclick.net` |
| `https://192.168.1.151/`, SNI `doubleclick.net`  | `HTTP/1.0 200`, same title, `Verify return code: 0 (ok)`                  |
| `http://192.168.1.151/dashboard`                 | the block page, not the dashboard                                         |
| `http://192.168.1.151:9090/stats`                | no answer in 5 s (dropped; the stats listener is not open)                |
| `dig doubleclick.net` at `.151` / `.53` / `.150` | `192.168.1.151` / `192.168.1.200` / `192.168.1.200`                       |
| `dig example.com` at `.151`                      | `172.66.147.243`                                                          |

On the Pi, 06:51: `nixos-fw` accepts tcp 22, 53, 80, 443 and udp 53; listeners are `.151:80`, `.151:443`,
`127.0.0.1:9090`, `:22`, `:53`; failed units 0; `glow version 3.0.0` from `/run/current-system/sw/bin/glow`, store path
`qjfncp558…`, the one the imperative install used. Then `nix profile remove glow` as root: 1 package removed, 0 kept,
`/root/.nix-profile/bin` gone, and a login shell still resolves the system `glow`.

Issues: #148 and #150 closed as completed, #149 as not planned, each with a comment carrying this evidence (#148
already had one comment from before).

## Decisions taken without the three answers

1. **Dashboard gating (old question 1): void.** No dashboard is reachable through 80/443.
2. **Deploy now or wait (old question 2): deployed.** The other Pi session had moved to master by then (generation 5
   from `261997f4e` at 02:49), so the stale private copy no longer reverts master. The deploy ran from a frozen
   worktree at a named rev, with no deploy in flight on evo-x2.
3. **Power (old question 3): unchanged, deployed anyway.** This boot still shows one `Undervoltage detected` line,
   zero `Voltage normalised`, hwmon flag 1. Three switches ran on that card since the boot (generations 3, 4 and 5)
   in the same state, and this one did not restart dnsblockd. The activation itself wrote 76 KB to disk; the closure
   copy is not in that figure.

## a) Fully done

- The three issues, end to end: module, host, green check with five negative legs, deploy probe, docs, deploy, live
  verification, imperative install removed, issues closed.
- The 18:06 report corrected in place, with its harvest log.

## b) Partially done

- evo-x2: proven at option level, not as a toplevel build (blocked by a foreign assertion).
- The Pi: running generation 6, booting generation 2. The firewall lines were read after a switch, not after a boot.

## c) Not started

- The row budget stopped a third row: a LAN-side monitor for the Pi's block page (§f 8).

## d) What went wrong

- **The 18:06 claim.** Status codes read as content. One `grep -o '<title>'` on the same response would have shown
  the block page. The repo already had the rule ("assert WHICH entity served it").
- **A broken pre-deploy check.** The Pi-side "is a deploy in flight" probe lost its quotes on the way through ssh and
  ran EMPTY. An empty read is not a zero. The switch log shows one clean activation, so nothing collided.
- **Two hours before the first edit, again.** The first stretch spent 37 minutes waiting on the red render fixture,
  whose failure list was predictable from the decision row.
- Small ones, each caught before it shipped: a heredoc syntax error in the deploy probe (`bash -n`), two edits sent
  to the wrong file (the tool refused), `env` and `xargs` as guarded names losing whole command lines, `rm -f` blocked
  by a hook.
- **Foreign state, flagged not touched:** `docs/services/rpi3-dns.md` and `docs/todo/services.md` were being edited by
  the other Pi session while I ported; my hunks went in beside theirs and the daemon committed both.

## e) What to improve

- Read bodies, not codes, on any listener that has a catch-all route. Written into both runbooks.
- New legs go into a green check. Written into the render fixture's header.
- A module that binds a LAN address opens its own ports. Done in `dns-blocker.nix`; `dns-failover.nix` and `caddy.nix`
  already did.
- A deploy probe covers what the deploy can break. The Pi's probe now reads the firewall and the block page.
- Time-box the first edit to the first half hour. Still unmet in this session.

## f) Things to do next, ranked

| # | Task                                                                                                                     | Impact | Effort | Category     |
| - | ------------------------------------------------------------------------------------------------------------------------ | ------ | ------ | ------------ |
| 1 | Owner: choose a credential for the Pi's stats listener (row in `docs/todo/services.md`)                                  | Medium | S      | Decision     |
| 2 | Upstream dnsblockd: fix F67 and the `zero_ip` doc (row in `docs/todo/upstream.md`)                                       | Low    | S      | Upstream     |
| 3 | Reboot the Pi when convenient; read the same `nixos-fw` lines after the boot                                             | Medium | S      | Verification |
| 4 | Rewrite the stale library row "Verify dnsblockd dashboard auth … with the sops token": that token was retired 2026-08-21 | Low    | S      | Queue        |
| 5 | gatus on evo-x2: block page of the Pi, `Host` set to a blocked name, body must contain `Domain Blocked`                  | Medium | S      | Monitoring   |
| 6 | evo-x2 toplevel does not evaluate: `buildcache` assertion names `projects-management-automation` (foreign)               | High   | S      | Blocked      |
| 7 | Unfree `kith-crm` at the floated rev breaks pure evals that force `crm-server` (foreign)                                 | High   | S      | Blocked      |
| 8 | Proper 5 V supply for the Pi (existing item)                                                                             | Medium | S      | Hardware     |
| 9 | The other Pi session's queued change to `scripts/rpi3-deploy.sh` comes after this one                                    | Low    | S      | Coordination |

## g) Questions I can not answer myself

1. **Should the Pi's stats listener get a credential?** Any local user on the Pi can use its admin API today. I would
   mint a random bearer token at first start into a root-only env file. It adds a unit to the start path of the DNS
   failover peer, so I did not do it unasked.
2. **May the Pi be rebooted for item f 3?** It has run about 16 hours on generation 2 (boot around 15:18 on
   2026-12-05, read from `/proc/uptime`) while generations 3 to 6 were switched in. A reboot is the only way to prove
   the firewall lines across a boot.
3. **Is the power supply still the USB port?** Every boot latches the undervoltage flag.

## Harvest log (§f, at authoring time)

- The 18:06 report's §f: items 2, 5, 6, 7 (written-out `dnsBlockResponse`), 8, 10, 11 to 18 and 20 are DONE by this
  change; items 3, 4, 9 and the token half of 7 are VOID with the corrected claim; item 19 is MOOT (the other session
  deploys from master); item 12 became the table above.
- This report's §f 1 and 2 are HARVESTED as library rows (`docs/todo/services.md`, `docs/todo/upstream.md`). §f 3, 5, 6,
  7 and 8 are deliberately NOT harvested as rows: 3 is a verification the owner schedules, 5 exceeded the three-row
  budget of this session, 6 and 7 belong to the sessions on those inputs, 8 exists already. §f 4 and 9 are one-line
  follow-ups for the next session on those files.
