# rpi3-dns: GitHub #148 #149 #150 triaged live, nothing edited yet — status and self-review

**Written:** 2026-12-05 18:06 CET on evo-x2, boot `9d597963`. Session started 16:11 CET at HEAD `9fc9154a9`.
**Ask:** "fix all PI3 related issues" from `gh issue list` — #150 (glow), #149 (block listener "unused"),
#148 (firewall drops TCP 80/443). The other nine open issues are not rpi3-dns items.
**Report describes HEAD:** `9e19ff220` (auto-commit 18:00).

**CORRECTED 2026-12-06 (follow-up: `docs/status/2026-12-06_07-00_rpi3-dns-issues-148-149-150-fixed-deployed-verified-dashboard-claim-corrected-status.md`):** the "Consequence" under "What the Pi's listener serves" is WRONG. The 200 answers from `192.168.1.151:80` were the block page, which that listener returns for every path, `/dashboard` included. The dashboard and admin API sit on the loopback stats listener (`127.0.0.1:9090`), read by response body on the Pi. Opening 80/443 therefore exposes no dashboard, and no dashboard credential was built: §f items 3, 4, 9 and the token half of item 7 are void, and question 1 in §g is void. What stands of the finding: the stats listener has no credential for LOCAL users (a `[decision]` row in `docs/todo/services.md`).

## Scope

**Verified in this session (each a fresh command, 16:11 to 18:06):**

- The three issue bodies, read with `gh issue view` (`title`, `body`, `labels`).
- Answers of the Pi's resolver, from evo-x2: `dig +short +time=3 +tries=1 doubleclick.net @192.168.1.151`
  → `192.168.1.151`. The same name at `@192.168.1.53` (the VRRP address) and `@192.168.1.150` → `192.168.1.200`.
  `example.com` → real addresses on all three. `dnsblock.home.lan`, `dnsblockd.home.lan`, `home.lan` at the Pi
  → `192.168.1.150`. `/proc/net/arp`: `.151` is `b8:27:eb:4e:4f:53`, `.53` is the VRRP `00:00:00:00:00:00`.
- The Pi, read-only over SSH as root by key, four base64-wrapped probes (17:19 to 17:25). Nothing was written
  to the Pi. The probe scripts are `~/.cache/rpi3-issues/probe{1..4}.sh` on evo-x2.
- Upstream source in the local checkout `/home/lars/projects/dnsblockd` (`76a54451`, carries foreign
  uncommitted changes; read only, nothing touched).
- Files read: `platforms/nixos/rpi3/default.nix`, `systems/rpi3-dns.nix`, `docs/services/rpi3-dns.md`,
  parts of `modules/nixos/services/dns-blocker.nix`, `modules/nixos/services/sops.nix`,
  `tests/test-dns-blocker-render.nix`, `docs/services/dnsblockd.md`, `flake/parts/checks/dnsblockd-guards.nix`,
  `lib/systemd.nix`, `platforms/nixos/system/{local-network,networking,dns-blocker-config}.nix`,
  `scripts/rpi3-deploy.sh`, `docs/agents/sso-dns.md` and `docs/agents/nix-flakes.md` in full, the pinned
  nixpkgs firewall modules, the head of `TODO_LIST.md`.
- `inputs.nixpkgs.outPath` of this flake = `/nix/store/59pnz1gpkii5dk7yqicznp9b4rxcnp63-source` (one `nix eval`).

**NOT verified here:**

- Nothing was evaluated, built or deployed from a changed tree: no file in the repository was edited.
- `pkgs.glow` for aarch64 was never evaluated. "Same package as the imperative install" rests on one fact:
  the imperative profile is locked to the same nixpkgs source path the flake pins.
- The Pi's rendered dnsblockd YAML was never read cleanly. One probe line exceeded the tool's 4096-character
  limit and the whole output was redacted; the retry used a regex that matched nothing. That the Pi's dnsblockd
  runs without OIDC and without a token rests on the module source, the host config, an empty
  `systemctl show dnsblockd -p EnvironmentFiles`, and the HTTP probes below.
- What `https://192.168.1.151/` presents when addressed by IP, and whether a certificate minted by the Pi's CA
  validates on a LAN client. Not probed.
- That a toplevel for the Pi builds from master right now. Not attempted.
- The upstream code at the revision the Pi runs (`814323e`). I read the local checkout, not that revision.
- CI was not inspected (the session-start probe reported 4 of 9 workflows green; a red workflow is not a gate).
- `docs/agents/integration-registry.md` was not read, although the routing table requires it before a service
  module is touched. No module was touched; it must be read first.

## The three issues

| Issue | Claim in the issue                                                                      | Verdict from the probes                                                        |
| ----- | --------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------ |
| #150  | `glow` is on the Pi only through an imperative install                                  | True. `/root/.nix-profile/bin` → `glow-3.0.0`; no `glow` in the system profile |
| #148  | Firewall on the Pi drops TCP 80/443, the dnsblockd listener is unreachable from the LAN | True. Chain `nixos-fw` accepts 22/tcp, 53/tcp+udp, ICMP and VRRP only          |
| #149  | `dns_block_response: zero_ip` answers `0.0.0.0`, so nobody reaches the 80/443 listener  | **False.** The Pi answers a blocked name with `192.168.1.151`                  |

### Why #149's premise is wrong

- Live: `dig doubleclick.net @192.168.1.151` → `192.168.1.151` (the Pi's own address, `services.dns-blocker.blockIP`).
- Source: `internal/dnsblock/dnsblock.go:18` in the dnsblockd checkout — "`BlockResponseZeroIP` returns 0.0.0.0
  (or configured block IP) for A queries". `zero_ip` is upstream's historical name for the address answer.
- Design on record: `docs/services/rpi3-dns.md` — "blocked names answer with 192.168.1.151 … so a client can tell
  which resolver answered", and "the failover peer terminates TLS for the block page while evo-x2 is down
  (owner decision, 2026-12-04)". `tests/test-dns-blocker-render.nix` pins that both hosts answer the same way.
- So the issue's second branch holds: block-IP mode is intended, and #148 is a real defect, not cosmetics.
  The issue's first branch (gate the listener off) would have removed the failover block page.

### What the Pi's listener serves (found while checking #148)

Probes on the Pi against its own listener, `curl -o /dev/null -w '%{http_code}' http://192.168.1.151<path>`
(generation 2, 17:19):

| Path                                         | Answer     |
| -------------------------------------------- | ---------- |
| `/`                                          | 200        |
| `/dashboard`                                 | 200        |
| `/stats`                                     | 200        |
| `/api/dashboard-data`                        | 200        |
| `/health`                                    | 200        |
| `POST /api/allow` (`domain=example.invalid`) | 403 (CSRF) |

Upstream `internal/server/handlers.go:792-794`: `hasValidDashboardAuth` returns true "when no auth is
configured (public dashboard)". The Pi has no OIDC (`oidcIssuerURL` is set only in
`platforms/nixos/system/dns-blocker-config.nix:235`, which the Pi does not import) and no token (the module
has no token option; the Bearer token was retired 2026-08-21, `modules/nixos/services/sops.nix:1160`).

**Consequence:** the "Proposed fix" in #148 (`networking.firewall.allowedTCPPorts = [ 80 443 ]`) would put an
unauthenticated dashboard and admin API on the LAN: DNS query history readable, allowlist editable. evo-x2
resolves through the Pi first, so that history includes evo-x2's queries. Opening the ports is still right
for the block page, but it needs a credential on the dashboard in the same change.

**CORRECTED 2026-12-06:** false, see the banner at the top. Every 200 above is the block page; the dashboard is on
`127.0.0.1:9090`.

Disclosure: the one POST above was shaped like a mutation. It was refused with 403 and no `allowlist` file
existed in `/var/lib/dnsblockd` after it (listing taken in the same probe).

### Live state of the Pi

- Generation 3 (`1s0qmdn1…`, built 17:18:07) is `/run/current-system`; `/run/booted-system` is still
  generation 2 (`zm0c516c…`). Generations 1 (12-04 14:48), 2 (12-05 03:48), 3 (12-05 17:18).
- `dnsblockd`, `keepalived`, `dnsblockd-attach-ip` active. Listeners: `192.168.1.151:80` and `:443`,
  `127.0.0.1:9090`, `*:53` tcp and udp.
- Clock agrees with evo-x2 (17:20:34 against 17:20:41 CET).
- RAM 885 MiB total, 624 used, 35 free; swap 442 MiB total, 116 used. Root 30 G, 4.6 G used.
- `glow`: not on the system profile. Imperative: `nix profile list` → `glow`, locked to
  `path:/nix/store/59pnz1gpkii5dk7yqicznp9b4rxcnp63-source` (the flake's nixpkgs).

### A parallel session is bringing up the same host

- `~/.cache/rpi3/deploy-4.log`: `start 17:11:32`, `end 17:18:38 rc=0`; "new units … home-manager-lars.service,
  nix-daemon.service". At 18:06 it was still the newest file in that directory: no deploy since.
- Its worktree `~/.cache/rpi3/wt2` sits at `2580f197a` with changes to `modules/nixos/services/sops.nix` and
  `platforms/nixos/rpi3/default.nix` and an untracked `platforms/nixos/rpi3/desktop.nix`. The same three files
  landed on master at 17:04 (`08cddc897`).
- It builds and deploys from a private copy, `~/.cache/rpi3/wt2-snap`. Among eval-relevant tracked files that
  copy differs from master only in `flake.lock` and `platforms/nixos/rpi3/default.nix`.
- **Drift:** master carries `pkgs.tree` and the `t` alias for root (since `631fc9327`, 14:43). The deployed
  generation 3 has neither. The Pi and master already disagree for this file.
- Consequence for this work: a deploy from master is a superset of what is running (I compared the files), but
  the next deploy from that stale copy would revert whatever I land. And both sessions edit
  `platforms/nixos/rpi3/default.nix`.

### Tree state

- Clean at 18:06. At session start one file was modified by someone else:
  `docs/status/tasks/2026-12-05_09-10_task-000001a242301cf6e54fad8494db00000000.md` (committed by the daemon
  at 16:14 as `d156e8fa8`). I did not touch it and did not flag it when I saw it — see (d).
- This session wrote only this report and the scratch files under `~/.cache/rpi3-issues/`.

## a) FULLY DONE

1. **All three issues triaged against the live host.** Evidence above. No issue was commented on or closed;
   all three are still open on GitHub.
2. **The false premise in #149 is proven false** by a live answer and by upstream source.
3. **The hazard in #148's proposed fix is found:** a public dashboard sits behind the port the issue opens.

No fix is done. Nothing in (b) or (c) has been written.

## b) PARTIALLY DONE

1. **Design for the fix** — decided in reasoning, not written down anywhere but here. Remaining: every line.
   Blocker: none technical. Effort to finish: M.
   - Module `services.dns-blocker.openFirewall` (default `true`) adds `blockPort` and `blockTLSPort` to
     `networking.firewall.allowedTCPPorts`. Precedent: `modules/nixos/services/caddy.nix:1233`. The pinned
     nixpkgs sorts and deduplicates the list, so evo-x2's rule set does not change.
   - Module `services.dns-blocker.dashboardAuthToken`, `"none"` (default) or `"generated"`. `"generated"`: a
     oneshot `dnsblockd-dashboard-token.service`, ordered like `dnsblockd-oidc-secret`, mints
     `/var/lib/dnsblockd/dashboard-token.env` once; dnsblockd reads it as `EnvironmentFile` without the `-`
     prefix, so a missing file fails the start instead of opening the dashboard. Script text in
     `scripts/lib/`, the `blocklist-freshness.sh` pattern, so a check can run the same text on x86_64.
   - Eval assertion: `openFirewall` and no `oidcIssuerURL` and no token fails evaluation. Escape hatch:
     `openFirewall = false` and hand-opened ports.
   - Host: `pkgs.glow`; `dashboardAuthToken = "generated"`; `dnsBlockResponse = "zero_ip"` written out with a
     comment that says what it means.
   - Tests: render-test legs for the Pi (ports present, token unit only there, assertion fires, escape hatch
     passes, a variant with `openFirewall = false` has no 80/443) and a `dnsblockd-dashboard-token-selftest`
     (mint, second run keeps the file, empty file is re-minted, stdout never carries the token).
   - Docs: `rpi3-dns.md`, `dnsblockd.md`, `DOMAIN_LANGUAGE.md`, one row in `docs/todo/upstream.md`.
   - Deploy with `nix run .#deploy-rpi3 -- switch`, verify live, then drop the imperative glow.

## c) NOT STARTED

| Item                                                                                             | Why not                                                                       | Still wanted      |
| ------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------- | ----------------- |
| Every edit above                                                                                 | The session spent its time reading and probing; stopped by the report request | Yes               |
| Read `docs/agents/integration-registry.md`                                                       | Skipped                                                                       | Yes, first step   |
| Proofs in a detached worktree (parse in the same batch as the edit, both host evals, the checks) | No edit yet                                                                   | Yes               |
| Deploy to the Pi and live verification                                                           | Waits on question 2 and 3 below                                               | Yes               |
| Remove the imperative glow from the Pi's root profile                                            | Needs the declarative one live first                                          | Yes               |
| Comment on and close the three issues                                                            | Nothing is fixed yet                                                          | Yes               |
| Queue rows for this report's follow-ups                                                          | Instruction was report, then wait                                             | After the answers |

## d) TOTALLY FUCKED UP

1. **This session: 115 minutes, zero edits, three issues still open.** Not blocked by anything external.
   Root cause: I read about twenty files end to end before touching anything, and two of them
   (`docs/agents/nix-flakes.md`, `docs/agents/sso-dns.md`) contributed nothing to this fix. The security
   finding needed the probes; it did not need the rest.
2. **The Pi's dashboard is public on the box** (200 on `/stats` and `/api/dashboard-data` with no credential).
   Shielded today only by the exact firewall rule #148 asks to remove. Severity: medium as long as the rule
   stands, high for the moment someone applies the issue's fix as written.
3. **Master and the running Pi disagree** (`pkgs.tree`, the `t` alias). Not caused here. Whoever deploys last
   from a stale tree reverts the other session's Pi state.
4. **I did not flag the foreign modified file at session start**, as `AGENTS.md` requires. It was harmless this
   time.
5. **Two wasted probe round trips on the Pi.** A typed `xargs` was blocked by the shell guard and took the
   whole command line's output with it. One probe printed a config line longer than the tool's limit and the
   output was redacted whole; my retry used a regex that matched nothing. Net effect: the YAML-key evidence I
   set out to collect was never collected, and the report says so in the scope.
6. **Stale runbook text:** `docs/services/dnsblockd.md:143` describes a `DNSBLOCKD_AUTH_TOKEN` from a sops
   template that `sops.nix:1160` says was retired 2026-08-21. It misled nobody this session, but it is the
   first thing a reader finds on dashboard auth.
7. **Low RAM headroom on the Pi** before any desktop lands: 35 MiB free with swap in use. Observed, not
   investigated.

## e) WHAT WE SHOULD IMPROVE

1. **The module owns its ports.** A service that binds a LAN address must open its own firewall ports, or the
   host forgets one (the cause of #148). Impact: this defect class disappears for dns-blocker.
2. **An opened port is every handler behind it.** Before opening a port, list what answers on it and how each
   handler is authenticated. #148's proposed fix skipped that step. Suggested: one sentence in the issue
   template or in `AGENTS.md` next to the consumer-grep rule.
3. **Eval-time tie between reachability and credential:** opened ports with an uncredentialed dashboard fail
   evaluation. A warning can be scrolled past for weeks.
4. **Name the address answer.** `zero_ip` next to `dns_block_ip` reads as "unused listener" (it did to the
   author of #149, and upstream's `FEATURES.md` F67 still says "return 0.0.0.0"). Upstream should accept a
   second value name and fix that line; the module should spell the meaning out.
5. **Time-box the reading.** For an issue triage: read the issue, the one file it names, probe live, edit
   within the first half hour. Deep reading only when a probe contradicts the issue.
6. **Deploys from a private copy reverts master.** A session that deploys from a worktree copy should refresh
   it from master first, or deploy from master after porting. The Pi is carrying that drift now.
7. **Runbook hygiene:** `dnsblockd.md:143` needs the real auth model (OIDC on evo-x2, token on a host without
   an IdP).
8. **The Pi's post-switch probe** (`scripts/rpi3-deploy.sh`) checks DNS only. A block-page request and a
   dashboard 401 from evo-x2 would have caught #148 at the first deploy.

## f) Things to do next, ranked

More than twenty real items did not come out of this session. This list is complete for its scope.

| #  | Task                                                                                                                               | Impact   | Effort | Category      |
| -- | ---------------------------------------------------------------------------------------------------------------------------------- | -------- | ------ | ------------- |
| 1  | Read `docs/agents/integration-registry.md`                                                                                         | Low      | S      | Process       |
| 2  | Module: `openFirewall` adds the block-page ports                                                                                   | Critical | S      | Bug           |
| 3  | Module: `dashboardAuthToken` gate, token script, unit                                                                              | Critical | M      | Security      |
| 4  | Module: assertion "opened ports need a credentialed dashboard"                                                                     | High     | S      | Security      |
| 5  | Module: `dnsBlockResponse` description and header comment say what `zero_ip` means                                                 | Medium   | S      | Documentation |
| 6  | Host: `pkgs.glow` in `environment.systemPackages` (closes #150)                                                                    | Medium   | S      | Enhancement   |
| 7  | Host: `dashboardAuthToken = "generated"`, `dnsBlockResponse` written out, comment on what `.151:80/443` serves                     | High     | S      | Bug           |
| 8  | Render-test legs for the Pi and the assertion, plus the `openFirewall = false` variant                                             | High     | M      | Quality       |
| 9  | `checks.dnsblockd-dashboard-token-selftest` in `flake/parts/checks/dnsblockd-guards.nix`                                           | High     | M      | Quality       |
| 10 | Proofs in a detached worktree: parse with the edit, evo-x2 and rpi3-dns evals, both checks, negative legs                          | High     | M      | Quality       |
| 11 | Deploy to the Pi (after questions 2 and 3)                                                                                         | High     | M      | Deployment    |
| 12 | Live verification: `iptables -S nixos-fw`, block page with a blocked name as `Host`, dashboard 401, `dig` parity, `glow --version` | High     | S      | Verification  |
| 13 | Remove the imperative glow from the Pi's root profile once the system one answers                                                  | Low      | S      | Cleanup       |
| 14 | Close #148 and #150 with the live evidence; #149 closed as "works as designed" with the corrected text                             | Medium   | S      | GitHub        |
| 15 | `docs/services/rpi3-dns.md`: packages, firewall, listener, sealed dashboard                                                        | Medium   | S      | Documentation |
| 16 | `docs/services/dnsblockd.md`: asymmetry paragraph and the stale token stanza at line 143                                           | Medium   | S      | Documentation |
| 17 | `docs/DOMAIN_LANGUAGE.md`: "Block-page listener", "Sealed dashboard"                                                               | Low      | S      | Documentation |
| 18 | `docs/todo/upstream.md`: dnsblockd accepts a second value name for the address answer, fixes F67                                   | Low      | S      | Upstream      |
| 19 | Tell the rpi3 bring-up session that its deploys revert master's `pkgs.tree` and `t` alias                                          | Medium   | S      | Coordination  |
| 20 | Block-page and dashboard probes in the Pi's post-switch script                                                                     | Medium   | S      | Monitoring    |
| 21 | Harvest this list into `TODO_LIST.md` and the domain libraries once questions 1 to 3 are answered                                  | Medium   | S      | Queue         |

## g) Questions I can not answer myself

1. **How should the Pi's dashboard be gated once 80/443 are open?** I would mint a random token on the Pi that
   nobody holds ("sealed": the panel stays on evo-x2, and an editable dashboard on the Pi would split the two
   allowlists). The alternatives are the evo-x2 token through sops, which makes the Pi a recipient of a third
   secrets file, or a public LAN dashboard, which is what upstream does with no credential. I can build any of
   the three; this is a posture choice.
2. **Deploy now or hold?** Another session deployed generation 3 at 17:18 from a private copy and will
   revert my change if it deploys again from it. I cannot reach that session. Do you want the deploy from
   master as soon as the fix is proven, or only after that session is finished?
3. **Is the Pi on an adequate 5 V supply now?** Every boot latches the undervoltage flag and the 14:45 report
   lists a proper supply as critical before any deploy. Deploy-4 went ahead regardless. If the supply is
   still the USB port, do you still want a deploy that restarts dnsblockd on that card?

## Harvest log (§f, 2026-12-06)

Resolved by the follow-up report `docs/status/2026-12-06_07-00_rpi3-dns-issues-148-149-150-fixed-deployed-verified-dashboard-claim-corrected-status.md`:
items 1, 2, 5, 6, 7 (written-out `dnsBlockResponse`), 8, 10 to 18 and 20 DONE; items 3, 4, 9 and the token half of
7 VOID (corrected claim); item 19 MOOT (the other Pi session deployed from master); item 12 became that report's
verification table; item 21 is this log. Item 18 is HARVESTED into `docs/todo/upstream.md`.
