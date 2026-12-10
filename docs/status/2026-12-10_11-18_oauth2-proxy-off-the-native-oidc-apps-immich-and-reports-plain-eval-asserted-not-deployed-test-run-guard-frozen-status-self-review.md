# oauth2-proxy off the native-OIDC apps: in tree, eval-asserted, not deployed (status + self-review, 2026-12-10)

**Scope.** Report on one owner order of 2026-12-10: "do it clean up the fucking oauth2-proxy from all programs that have native OAuth". Describes HEAD `b655cf1dc` (`git rev-parse --short HEAD` at 11:18). The self-review the owner asked for (what was forgotten, what could be better, what to improve) is folded into sections d and e; no separate review file was written, the owner named this one path.

**Verified in this session (command, exit status, time):**

- Inventory from eval truth: `nix eval --impure --json` over `services.integration` of evo-x2 in a frozen worktree, rc 0 in 11 s at 02:45 (15 Pocket ID clients: 12 on `plain` registry entries, 3 behind hand-written plain vHosts, 2 behind the gateway: `immich`, `reports-system`); `sudo -n ls /var/lib/pocket-id/client-secrets/` (13 app secrets plus `oauth2-proxy`; public clients have no file).
- Before-state probe `~/.cache/oauth-cleanup/probe-external.sh` (curl with `--interface 100.112.252.86`, the host's NetBird address, against the system CA bundle), runs at 02:39:15 and 11:11: both vHosts and Immich's `/api/server/ping` answer `302 https://auth.home.lan/oauth2/sign_in?rd=…` to the off-LAN source; the LAN source gets 200, 200, 200, 401.
- Negative test `CASES=authlayer bash scripts/negative-test-lints.sh` in a worktree at `1e7de9866` plus my edits: `2 passed, 0 failed`, ended 03:27:46 (pristine toplevel eval green; immich put back behind `protected` makes the eval throw the assertion).
- Toplevel evals of committed HEADs in frozen worktrees: `5f9f128b3` rc 0 (06:13:17 to 06:15:40, drv `6dk4xxnm…`), `c05e7dbfb` rc 0 (11:11:01 to 11:12:55, drv `132p1wih…`).
- Tree render at `044528a83`: `vhost-layers` derivation `b77lf1z3…` reads `plain immich 2283` and `plain reports 8113` (21 plain, 31 protected, 52 vHosts); formatted Caddyfile derivation `zjlachymj…` has 0 `forward_auth` lines in the four `immich` and `reports` site blocks and 1 each in `dash`, `signoz`, `problems`.
- Service Matrix regenerated from eval and compared with `cmp`: identical to the committed block after my two row edits.
- Lints: `nix fmt -- <files> --fail-on-change` rc 0 with `0 changed`; `shellcheck --severity=warning scripts/negative-test-lints.sh` rc 0; `statix check` rc 0 on the four Nix files; `deadnix` clean.
- TODO gate `bash scripts/check-todo-system.sh` at 05:33: rc 0, open queue rows 3583 against cap 3555, 132 DRIFT, 150 UNHARVESTED (the 2026-12-09 baseline was 3583 / 132 / 146). A second run after this report's edits is in the command appendix.
- Live: `/etc/caddy/vhost-layers` of the running generation `system-1043` still reads `protected immich 2283` and `protected reports 8113` (20 plain, 31 protected of 51, read 11:09); newest profile link `system-1043`; `/var/log/systemnix-deploys/`: the only attempt today is another session's, `2026-12-10_02-44-52.log: deploy exited code=12 … after 1s`.
- Guard journal: `IO-PAUSE (trip #15531)` SIGSTOPped my eval's nix-daemon worker (pgid 4031582, `D 3/6`) at 02:23:09; `IO-RESUME … hard cap 3600s reached` at 03:23:11; at 11:11 the guard had tripped 23 times in the last 60 minutes, last at 10:57:06 (`trip #15615`).

**NOT verified in this session:**

- Nothing is deployed. "Live since generation N" does not exist yet; every doc that describes the new state says "in tree; live with the next deploy".
- No real login from outside the LAN with a phone or browser (needs the owner's passkey and the deploy). "The Immich mobile app will work off the LAN" rests on the ping probe and the vHost structure, not on a phone.
- The 13 other Pocket ID apps: `plain` vHost and a registered client are verified from registry truth; a working Pocket ID login on each was not probed.
- Whether the pairing ever caused an "infinite redirect loop" (the glossary's wording): never tested, and after the deploy it can no longer be observed on these two apps.
- The negative-test leg ran on a worktree copy taken before two comment dates were corrected (functionally identical). The control side was re-proven on the final bytes by the two full evals; the fail leg was not re-run.
- The shared working tree's toplevel eval: one attempt died rc 102 (`contents have changed`, 06:08:41 to 06:10:50) under other sessions' edits; proven in frozen worktrees instead. Right now two other-session files are modified in the tree.
- CI state of `negative-tests.yml`: taken from AGENTS.md, not re-read. So how often the new leg runs unattended is unknown.
- What the tq pool harvests: the pool's filter was not read (out of this turn's scope).

## 0. Live state at report time (2026-12-10 11:11)

| Item                              | Reading                                                                                                  |
| --------------------------------- | -------------------------------------------------------------------------------------------------------- |
| HEAD                              | `b655cf1dc` at 11:18 (tree clean; the daemon had committed every edit of this session)                   |
| Running system                    | generation `system-1043` (`67h6lzd4wj8…`), newest profile `system-1043`: no deploy since 2026-12-07 21:51 |
| Live layers                       | `protected immich 2283`, `protected reports 8113` (20 plain, 31 protected of 51)                          |
| Tree layers (HEAD render)         | `plain immich 2283`, `plain reports 8113` (21 plain, 31 protected of 52)                                  |
| Off-LAN probe                     | both vHosts and Immich's ping: `302` to `auth.home.lan/oauth2/sign_in` (unchanged since 02:39)            |
| Deploy gates                      | IO PSI some avg10 2.3 % / avg60 7.9 % (pressure gate would pass); guard trip at 10:57:06 (trip-recency gate refuses until 60 minutes after the last trip) |
| Deploy lock                       | no `deploy`, `nh os` or `switch-to-configuration` process                                                |
| Memory                            | MemAvailable 30.1 GB, SwapFree 27.3 GB of 64.9 GB                                                          |
| Boot                              | `9d597963-…`, unchanged since the session's first read                                                     |

## a) FULLY DONE

1. **Inventory.** Every app that holds a Pocket ID client, with its vHost layer, from registry truth plus the live secret directory: forgejo, gatus, paperless, browser-history, cv, crm, miniflux, geometrikks, opencloud, media-atlas, summit-planner, the dnsblock portal and monitor365 were `plain` already; `immich` and `reports-system` were the only two behind oauth2-proxy.
2. **Both flipped.** `modules/nixos/services/immich.nix:380` and `modules/nixos/services/reports-system.nix:313` set `vHost.layer = "plain"` (daemon commits `f2c7423ef`, 04:00:54). The Immich tile reads "Pocket ID sign-in" instead of "SSO via vHost". Module headers say why.
3. **The rule is enforced.** `modules/nixos/services/integration.nix` asserts `oidcBehindForwardAuth`: an enabled entry with an `oidc` block and `vHost.layer = "protected"` fails every evo-x2 eval (daemon commit `91337a9bf`, 04:06:09). Negative leg `authlayer/native-oidc-reprotected` in `scripts/negative-test-lints.sh`, group added to the pristine-control filter line.
4. **Rendered artifacts of the tree match.** `vhost-layers` and the formatted Caddyfile of the tree carry no forward-auth for the two vHosts (derivations and counts in the scope list).
5. **Service Matrix** rows for `immich` and `reports-system` re-stamped from eval; byte-identical to the generator's output.
6. **Docs follow the tree.** `docs/agents/sso-dns.md` (layer table re-derived from the registry; registration step corrected; Immich note replaced), `docs/agents/forward-auth.md` (positive case corrected, enforcement section added), `docs/agents/integration-registry.md` step 8, `docs/services/{immich,reports-system,oauth2-proxy,caddy}.md`, `CHANGELOG.md`, the eval-time row of `AGENTS.md`.
7. **Bookkeeping.** Row "reports-system: flip the registry layer…" retagged `[decision]` to `[blocked:deploy]` with the remaining steps; row "…turn the two prose-only guards…" marked part (1) landed; row "Refresh the SSO-layer table…" ticked in library and (this pass) in the queue.
8. **A gotcha landed in AGENTS.md** (this pass): a nix eval that stops progressing is usually a guard-frozen nix-daemon worker, with the probe and the release recipe.

## b) PARTIALLY DONE

1. **The cleanup is in tree, not live.** Works now: config, assertion, rendered artifacts. Open: the deploy, the post-deploy read-back, the owner's real login. Blocker: `scripts/deploy.sh` entry gates (IO pressure, guard trip within 60 minutes). Effort: S, one gated deploy (20 to 40 minutes on this box) plus 5 minutes of probes.
2. **Deploy-time proof is hand-made.** The post-deploy battery probes vHosts from the LAN, where the gateway never applied, so nothing at deploy time checks that it is gone. The probe script exists under `~/.cache/oauth-cleanup/`; a battery leg does not. Effort: S to M.
3. **Row "…turn the two prose-only guards into eval checks":** part (1) landed as an assertion; part (2), PKCE on public Pocket ID clients, is untouched. Effort: S.
4. **Four docs, the CHANGELOG entry and one TODO row carry "in tree; live with the next deploy".** They need the generation number after the deploy. Effort: S.
5. **The pin sees registry entries only.** Hand-written protected vHosts (`tasks`, `seo`, `problems`, the conditional `monitor`) are outside the assertion; none of them is a native-OIDC app today.

## c) NOT STARTED

1. **Deploy and verification.** Waits on a calm window (see section 0) and on the owner's say (ordered report-then-wait). Still wanted: it is the order's last mile.
2. **PKCE assertion for public clients.** Not asked for in this order; row exists.
3. **The owner's real off-LAN login** on Immich (mobile app) and reports. Needs the deploy and the owner.
4. **Second half of the forward-auth doctrine** (an auth-less app on a `plain` vHost reachable from outside). Needs a design decision; row minted in this pass.
5. **Pocket-ID-only login on the two apps** and **amending the daemon commits**: the owner's open questions from the 2026-12-09 report, unanswered, untouched.

## d) TOTALLY FUCKED UP, and what I forgot

1. **The order is not live.** Six hours after the first attempt the owner's apps still send off-LAN clients through oauth2-proxy (probe 11:11). Cause: the IO storm; the deploy gates refused another session at 02:44 and I did not fire a doomed attempt. No harm beyond that: LAN behavior is unchanged and was never gated.
2. **I forgot the queue twin.** I ticked "Refresh the SSO-layer table…" in `docs/todo/pipeline.md` and left its one-liner in `TODO_LIST.md` open for six hours. The gate did not catch it: `[x]` rows are exempt from its pairing check by design (`scripts/check-todo-system.sh` line 18). Ticked at 11:15.
3. **Wrong date at first.** I dated the owner's ruling 2026-12-09 from the session context; `date` showed 2026-12-10 02:27. Caught while timing the harness, not by procedure; four Nix comments and two script comments were corrected before anything was committed.
4. **Miscounted the gateway's reach.** "28 registry entries plus `tasks` and `seo`" missed the hand-written `problems` vHost; the rendered `vhost-layers` (31 protected) showed it. Three docs corrected at 06:20.
5. **A two-eval test run took 1 h 16 min** because the guard froze its nix-daemon worker for exactly one hour. I polled four times over 50 minutes and read it as slow; the diagnosis (worker state `T` in `/proc`) came at about 03:10. The knowledge is in the guard runbook; I did not know to look.
6. **A predictable wasted eval.** I ran the full toplevel eval on the shared tree while other sessions were editing; it died rc 102 after 2 minutes. The rule (prove in a frozen worktree) is in AGENTS.md and I knew it.
7. **My `nix fmt` touched another session's lines.** Formatting the whole harness file reindented 3 lines of the `sdimage` group (daemon commit `642ac1365`). Harmless, not mine.
8. **The docs I inherited were wrong in four places.** `forward-auth.md` named gatus as the positive case for the gateway while gatus has a Pocket ID client and a plain vHost; `caddy.md` listed `health` and `index` as plain and `voice`/`whisper` as live; `sso-dns.md` told readers to register clients in the wrong file and its Layer 1 list missed nine apps. All fixed. None of it was caused by this session.
9. **One contradiction left standing.** AGENTS.md says the pool harvests only `TODO_LIST.md` and never blocked work; the queue header says the pool harvests `[blocked:deploy]` tags. I retagged a row to `[blocked:deploy]` following the routing rule without knowing which sentence is true.

**Self-review (the twelve questions, short).**

| Question | Answer |
| -------- | ------ |
| Forgotten? | The queue twin (d.2); `scripts/session-start-probe.sh` was never run; the date (d.3); `problems` (d.4). |
| Stupid that we do anyway? | A read-only eval can be frozen for an hour by the guard because it shares a cgroup with builds. |
| Could have done better? | Diagnose the worker state at the first slow poll; read the rendered `vhost-layers` before the registry; keep one worktree to the end instead of creating three. |
| Could still improve? | Section e. |
| Did I lie? | No deliberate lie. Two claims were imprecise and are corrected here: "15 apps sign in with Pocket ID" is config truth, a login was probed on two of them; "the mobile app could not reach the API" is proven for one unauthenticated route, not by a phone. |
| Less stupid? | The assertion (done), a deploy-time off-LAN leg (f.4), the AGENTS.md gotcha (done). |
| Ghost systems? | One seen: Caddy copies `X-Auth-Request-User` and `X-Auth-Request-Email` to every protected backend and the oauth2-proxy runbook calls it useful; nothing in the tree reads them (grep over `modules/`, `lib/`, `platforms/`: one hit, the copy line). No consumer, no value today, not harvested. |
| Scope creep? | Small: adjacent doc fixes (the registration step, `voice`/`whisper`) rode the order. The assertion is the pin for the order itself. |
| Removed something useful? | Immich's second gate for external browsers. What an external browser meets now is Immich's own login, which launches Pocket ID at once (password login disabled). The mobile app gains. |
| Split brains created? | Two: the count "28" sat hand-copied in two living docs until this pass (removed, the matrix is the list); the rule's name `oidcBehindForwardAuth` is now cited in five prose places that will drift if it is renamed. |
| Tests? | One negative leg plus the pristine control. No leg for hand-written vHosts, none for the doctrine's second half, nothing at deploy time. The harness that runs the leg is itself a victim of the guard freeze and its CI workflow is red per AGENTS.md. |
| Re-verified inherited claims? | Five were: three were wrong (d.8), the "31 of 50 protected" figure from the 2026-12-09 summary re-measured as 31 of 51, the "hybrid is deliberate" claim overridden by the owner's order and checked by probe. Not re-verified: the pool-harvest sentences (d.9). |

## e) WHAT WE SHOULD IMPROVE

1. **Prove the cleanup at deploy time, not by hand.** An off-LAN-source probe in `scripts/post-deploy-check.sh` for native-OIDC vHosts. Impact: the gateway can come back without anyone noticing. Fix: extend the queued Pocket ID door leg (done in the row).
2. **Do not hand-copy counts or lists that eval can render.** The layer lists in `sso-dns.md` and the "Used by" column in `caddy.md` drift every time a service is added; the Service Matrix is generated and stays right. Fix: render them with `lib/registry-matrix.nix` or strip the names.
3. **The gate should see a half-tick.** A queue one-liner left open behind a `[x]` library row passes clean. Fix: a check that compares the two tick states by title.
4. **A frozen eval should say so.** The harness and long evals should print the worker's state and the guard pointer after N minutes without progress.
5. **One sentence for what the pool harvests.** Resolve d.9 in whichever file is wrong.
6. **Keep the rule in one place.** Five docs restate the assertion by name; one statement in `forward-auth.md` and pointers elsewhere would stop the next rename from splitting.
7. **Report-time habit: `date` first.** The session context carries a start date; the clock is the truth.
8. **The TODO header's `[blocked:deploy]` routing needs one clear sentence** (see question 2).

## f) Next things (ranked; 20 real items, not padded to 50) and where each landed

| # | Task | Impact | Effort | Type | Landed |
| - | ---- | ------ | ------ | ---- | ------ |
| 1 | Deploy through the gated path when the box is calm; read `/etc/caddy/vhost-layers` and re-run the off-LAN probe | Critical | S | Delivery | existing row "reports-system: flip the registry layer…" (`[blocked:deploy]`), extended |
| 2 | Flip the deploy-pending wording in the four docs, the CHANGELOG entry and the row to "live since generation N" | High | S | Docs | same row |
| 3 | Owner: one real off-LAN Immich mobile sync and one reports login after the deploy | High | S | Owner | same row |
| 4 | Post-deploy leg from an off-LAN source: a native-OIDC vHost answers its own login, never the oauth2-proxy sign-in | Medium | S | Feature | existing row "post-deploy-check: add a Pocket ID door leg…" (library row extended) |
| 5 | Assert `pkceEnabled = true` on every public Pocket ID client, with a negative leg | Medium | S | Bug class | existing row "…turn the two prose-only guards…", part (2) |
| 6 | Decide the doctrine's second half: `publicByDesign` opt-out for plain entries without `oidc`; correct or evidence the glossary's "infinite redirect loop" | Medium | M | Decision | NEW library row in `docs/todo/services.md` (`[decision]`) |
| 7 | Gate: flag a queue one-liner still open when its library row is `[x]` | Medium | S | Tooling | NEW library row in `docs/todo/pipeline.md` (queue twin owed) |
| 8 | Render the layer lists (sso-dns, caddy helper table) from the registry | Medium | M | Docs tooling | NEW library row in `docs/todo/pipeline.md` (queue twin owed) |
| 9 | Resolve the pool-harvest contradiction (AGENTS.md vs queue header) | Medium | S | Docs | NOT harvested: needs the pool's filter, outside this turn; question 2 |
| 10 | `scripts/negative-test-lints.sh`: print the daemon worker's state and the guard pointer when a case stops progressing | Low | S | Tooling | NOT harvested: the AGENTS.md bullet covers the reader; no ask for a harness change |
| 11 | Cover hand-written protected vHosts with the forward-auth pin, or move them into the registry | Low | M | Hardening | NOT harvested: no live instance; the blind-spot audit already pushes vHosts into the registry |
| 12 | Re-prove the deploy rev's toplevel eval (the proof here covers `c05e7dbfb`) | Medium | S | Delivery | standard deploy step, no row |
| 13 | Decide keep-or-drop for the `X-Auth-Request-*` header copy (no consumer) | Low | S | Decision | NOT harvested: no consumer, no ask |
| 14 | Pocket-ID-only login on the two apps (upstream recipe in `docs/todo/upstream.md`) | Owner | L | Owner | existing `[decision]` row in `docs/todo/upstream.md` |
| 15 | Daemon commit messages for this session's edits | Owner | S | Owner | question 3 of the 2026-12-09 report, unanswered |
| 16 | `FEATURES.md` Caddy row still says "16+ virtual hosts (14 auth-protected)" | Low | S | Docs | NOT harvested: outside this change, FEATURES has its own re-derivation cadence |
| 17 | Run `CASES=authlayer` once on a calm box for a clean timing | Low | S | Test | no row |
| 18 | Extend the negative group with a second entry (reports-system) if the assertion ever grows per-entry logic | Low | S | Test | no row |
| 19 | Add Immich to the Pocket ID door leg once its login route is stable | Low | S | Monitoring | folded into row 4 |
| 20 | Prune the ticked queue row and the ticked library row in the next TODO pass | Low | S | Bookkeeping | the pass owns it |

Queue effect of this pass: one row closed (the queue twin of "Refresh the SSO-layer table…"), none minted; the three new rows are library-only.

## g) Questions I cannot answer myself

1. **Who fires the deploy?** At 11:11 the pressure gate would pass (IO PSI avg10 2.3 %) and the trip-recency gate refuses until 60 minutes after the last guard trip (10:57:06). You ordered report-then-wait, so I did not fire it. Say "deploy" and I run the gated deploy and the read-back as soon as the gates pass, or run it yourself.
2. **Is `[blocked:deploy]` dispatched to pool agents or not?** The queue header says the pool harvests that tag; AGENTS.md says blocked work is never harvested. I left "reports-system: flip the registry layer…" at `[blocked:deploy]` because its remainder is exactly a deploy plus a probe. If a pool agent should not be the one to deploy, I retag it `[watch]`.
3. **The two apps' login pages (your open question from 2026-12-09):** Pocket ID only, which removes the app-local passkey form through a three-repo change, or keep both methods?

## Command appendix

```bash
# inventory (registry truth)
nix eval --impure --json --expr '… builtins.mapAttrs (n: e: { inherit (e) enable subdomain; layer = e.vHost.layer; port = e.port; oidc = e.oidc != null; }) …'
sudo -n ls -la /var/lib/pocket-id/client-secrets/
# before/after probe (off-LAN source = the host's NetBird address)
bash ~/.cache/oauth-cleanup/probe-external.sh
# negative test and full evals, each in a detached worktree (git worktree add --detach ~/.cache/<topic>/wt <rev>)
CASES=authlayer bash scripts/negative-test-lints.sh
nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath
# rendered artifacts of the tree
nix build --impure --no-link --print-out-paths --expr '(builtins.getFlake "path:<repo>").nixosConfigurations.evo-x2.config.environment.etc."caddy/vhost-layers".source'
nix-store --realise <Caddyfile-formatted.drv>   # building the etc entry's string fails: it is a file inside the output, not the output root
# bookkeeping
bash scripts/check-todo-system.sh
nix fmt -- <files> --fail-on-change
```

Scratch evidence: `~/.cache/oauth-cleanup/` (probe outputs, harness log, registry truth JSON, regenerated matrix, gate output, eval logs). The three throwaway worktrees were removed.
