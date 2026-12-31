# media-atlas ⇄ Pocket ID (OIDC): wiring proven in tree, NOT live, the sign-in button still answers 500

**Report time:** 2026-12-07 11:13 CET (`date`). **Pinned:** SystemNix `c3a016aaa`, media-atlas `268045edd`
(SystemNix lock at `cec668dd`), live generation `system-1041-link`.

**Task:** "Make sure /home/lars/projects/media-atlas is properly connected to OAuth!" Pocket ID at
`https://auth.home.lan` is the sole IdP (Layer 1, native OIDC).

> **Annotation 2026-12-07 16:55 (Pocket ID continuation session):** the lock claims in this report
> are stale. The lock rev `cec668dd` (and the upstream head `268045ed` that follow-up 21 wanted to
> float to) deadlocks in `go test`: a development-posture `log/slog` re-entry in
> `internal/identity/csrf.go`, root-caused with the goroutine dump in
> [the 16:07 report](./2026-12-07_16-07_media-atlas-oidc-deploy-blocked-by-three-red-upstream-tips-lock-rollback-proven-keep-going-build-gates-shut-by-io-storms-full-status-self-review.md),
> so its `atlas` derivation cannot pass checkPhase. The lock was rolled back to `dda43cdc` (carries
> the OIDC fix, green checkPhase) in `e0df0788` at 15:35. Follow-up 21 is on hold until the deadlock
> is fixed upstream; the 16:07 report carries the current state.

## Scope line

**Verified in this segment (every line below was a command run and read back):**

- Live: `readlink /run/current-system` = `…nixos-system-evo-x2-27.05.20261201.c555305`; profile
  `system-1041-link` (created 12-06 19:23:52). `/run/current-system/etc/systemd/system/media-atlas.service`
  lines 2, 8, 16: binary `atlas-36dadcb`, no `--auth-oidc-*` flag, no `pocket-id-provision.service`.
- Live probes at 11:11 (`~/.cache/media-atlas-oidc/probe/live-door.sh`, which sources the production lib):
  auth gate rc=0 PASS; Pocket ID door rc=1 `/auth/oauth/pocket-id/begin returned 500 … sign-in door is
  BROKEN`; the issuer and register legs were not sent.
- `journalctl -q -u media-atlas.service --since "2026-12-07 00:00"`: nil-pointer panic plus `status=500` on
  `/auth/oauth/pocket-id/begin` at 02:27:25 (client 192.168.1.150), 05:38:20 (client 192.168.1.22) and
  11:11:03 (my own probe).
- `sudo -n ls -la /var/lib/pocket-id/client-secrets/ | grep media-atlas` → no match: the client is not
  provisioned.
- In-tree proof at rev `64cc8c988` (frozen worktree `~/.cache/media-atlas-oidc/wt`): `nix eval … evo-x2.config`
  rc=0 after 10m39s (`~/.cache/media-atlas-oidc/eval-2.json`); the unit file was built
  (`…r4i36i1qs8prw57n9k41ypl612yqwywq-unit-media-atlas.service`) and read.
- `git diff --stat 64cc8c988..HEAD -- modules/nixos/services/media-atlas.nix` → empty: the module did not move
  after its proof.
- `bash scripts/test-post-deploy-probe-fixtures.sh` → rc=0, `209 passed, 0 failed`, 77 s (run at 11:05).
- `shellcheck --severity=warning` and `bash -n` on `scripts/lib/media-atlas-auth-gate-probe.sh`,
  `scripts/test-post-deploy-probe-fixtures.sh`, `scripts/post-deploy-check.sh` → rc=0, no output.
- Upstream: `git show cec668d:internal/identity/oidc.go` line 184 is
  `func newOIDCProvider(opts Options, redirectURL string) (oidcProvider, error)`; `dda43cd` is an ancestor of
  the lock rev (`git merge-base --is-ancestor`).
- Deploy attempts in `/var/log/systemnix-deploys/`: 03:38 (ends with `deploy exited code=0`, no switch),
  09:02 (`DEPLOY BLOCKED`), 11:02 (still running at report time: PID 554826, battery at check 20).
- `nix-instantiate --parse modules/nixos/desktop/pastebot-parity-audit.nix` → rc=1 at report time (a foreign
  session's in-flight edit, see d5).

**NOT verified here:**

- That the wiring works on the live host. Nothing was switched: the first start of the OIDC unit, the
  provisioner creating the client and the first Pocket ID login are all still ahead.
- Check builds (`post-deploy-probe-selftest`, `deadnix`, `statix`), `nix flake check --no-build` and
  `scripts/test-deploy-pipeline.sh`: not run in this segment (and the shared tree does not parse at report
  time).
- Upstream `go test ./...` and the lint run: those results are from the earlier segment (logs under
  `~/.cache/media-atlas-oidc/`), not re-run. Upstream moved by three foreign commits since.
- Whether an account was registered during the open-registration window (`/var/lib/media-atlas/atlas.db` was
  not read).
- The eval proof covers `64cc8c988`, not HEAD `c3a016aaa`: the module is identical, the rest of the tree moved.
- Why the 03:38 deploy logged `code=0` without a switch. Not investigated (out of scope by instruction).

## Headline

The fix for the owner's failure exists twice, upstream and in SystemNix, and is live nowhere. Every click on
"Sign in with Pocket-id" at `https://map.home.lan` still answers 500, most recently at 05:38:20 from a second
device (192.168.1.22). The live hub is the passkey-only build with open self-registration and one account slot.

## Self-review: what I forgot, what I could have done better

1. **I did not re-read the live generation when this segment started.** I trusted the hand-off summary
   ("gen 1041") and checked the host again only when this report was requested, eight hours later. Nothing
   had switched, so the claim held, but I could not have known.
2. **I did not try to deploy.** The module proof was complete at 03:18. From then until 11:13 I worked on
   verification tooling (issuer leg, mutation legs) while the owner hit the dead button again at 05:38. The
   tooling is better for it; the owner's sign-in is not.
3. **I did not check for an in-flight deploy before and during my edits.** Three attempts ran in that window
   (03:38, 09:02, 11:02). They were blocked by things outside this task, but a `pgrep -f 'bin/deploy'` at
   each phase belongs in the routine.
4. **I added scope ahead of the plan's remaining steps.** The issuer-acceptance leg and the Leg F mutation
   legs were not in the hand-off. The planned negative-test group for the module assertion, the check builds,
   the pipeline test and every documentation update are still open.
5. **Docs were written last, so they do not exist yet.** `docs/services/media-atlas.md` still describes a
   passkey-only hub while the tree provisions an OIDC one.
6. **Two bugs of mine were caught only by running:** the first fixture server hard-coded a 200 login page
   (one red leg), and the mutation "register POST first" matched the globals-reset line instead of the curl
   line, so it was a no-op that read as "the battery stayed green". Both fixed; the second one is why the
   mutation now greps for the curl line.
7. **Smaller slips:** em dashes in freshly written shell strings (house rule, fixed for my lines), a `busctl`
   object path without the `_2e` escape for `.service` (read failed, no effect), `${PIPESTATUS[0]}` in the
   tool shell (the documented trap), and the todo list was not kept current.

## a) FULLY DONE

| # | What                                                                                                                                                                                                                                                                                                                                                                    | Evidence                                                                                                                                                                                                                                                                                                                                                                                                                   | Scope                                                                                                                             |
| - | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------- |
| 1 | Upstream root cause fixed: a typed-nil `*lazyProvider` made `HasOAuth2()` true without a provider, so a passkey-only hub rendered a dead Pocket ID button that panicked with a nil pointer. `newOIDCProvider` now returns the package interface, the forwarder answers 404 on `/auth/oauth/*` without a provider, regression tests added.                               | In `github/master` since the earlier segment (`dda43cd`); the SystemNix lock rev `cec668d` carries the new signature (line 184, read at 11:13). Test and lint runs are from the earlier segment.                                                                                                                                                                                                                           | media-atlas `internal/identity/{oidc.go,oidc_test.go,identity_test.go}`, `internal/cli/{serve_auth.go,authgate_assembly_test.go}` |
| 2 | SystemNix module wiring: `hub.auth.oidc` (issuer, client id `media-atlas`, secret via `${CREDENTIALS_DIRECTORY}`), `LoadCredential` on the serve unit, `SSL_CERT_FILE`, `after`/`wants` on `pocket-id-provision.service`, the Layer 1 registry row with PKCE and callback, `autoRotation.clientConsumers."media-atlas"`, a gatus 302 check and two `config.assertions`. | Eval at `64cc8c988`: ExecStart carries the three `--auth-oidc-*` flags, `LoadCredential=pocket-id-secret:/var/lib/pocket-id/client-secrets/media-atlas`, exactly one client `media-atlas` (pkce, `https://map.home.lan/auth/oauth/pocket-id/callback`), `rot["media-atlas"] == ["media-atlas.service"]`, `failedAssertions == []`. Rendered unit file shows `${CREDENTIALS_DIRECTORY}` single-`$`. Module unchanged since. | `modules/nixos/services/media-atlas.nix`                                                                                          |
| 3 | Pocket ID door probe `media_atlas_oidc_probe`: login page links the button, begin → 302 to the issuer with client id, registered callback and PKCE, **Pocket ID accepts the replayed request** (its error redirects are detected and decoded), registration route closed. The register POST is mutation-proof by construction (invalid JSON body).                      | shellcheck rc=0; live run at 11:11 gives the correct `BROKEN` verdict on the live hub and stops before the issuer leg.                                                                                                                                                                                                                                                                                                     | `scripts/lib/media-atlas-auth-gate-probe.sh` (300 lines)                                                                          |
| 4 | post-deploy battery calls the door probe after a closed gate on a hub started with `--auth-oidc-issuer`; SKIP with a named reason otherwise.                                                                                                                                                                                                                            | Wiring pinned by Leg C of the fixture battery.                                                                                                                                                                                                                                                                                                                                                                             | `scripts/post-deploy-check.sh` (+30 lines)                                                                                        |
| 5 | Fixture battery: Leg E (16 legs, request-recording hub and issuer in one python3 process, order pinned through a hits file), Leg F (4 mutation legs plus a comment-only control), Leg C pins.                                                                                                                                                                           | `209 passed, 0 failed`, rc=0, 77 s at 11:05. Before Leg F: 204/0 in 15 s.                                                                                                                                                                                                                                                                                                                                                  | `scripts/test-post-deploy-probe-fixtures.sh` (646 lines)                                                                          |

## b) PARTIALLY DONE

| # | What works now                                                  | What remains open                                                                                                                                                   | Blocker                                                                                                     | Effort                 |
| - | --------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- | ---------------------- |
| 1 | The wiring is in HEAD and eval-proven.                          | It is not live. No attempt of mine; three foreign attempts did not switch.                                                                                          | The 11:02 attempt is still in its battery; the shared tree does not parse (d5); 13 stale vendorHashes (d4). | S once the tree parses |
| 2 | The probe suite is complete and green.                          | The nix sandbox run of it (`checks.x86_64-linux.post-deploy-probe-selftest`), `deadnix`, `statix`, `nix flake check --no-build`, `scripts/test-deploy-pipeline.sh`. | Same eval blocker for the Nix legs; not attempted for the pipeline test.                                    | S                      |
| 3 | Eval proof at `64cc8c988`.                                      | Re-proof at the rev that will actually deploy, from a frozen worktree.                                                                                              | HEAD moves every few minutes.                                                                               | S                      |
| 4 | None of the documentation.                                      | Runbook, SSO table, CHANGELOG, TODO rows, queue rows, media-atlas plan note.                                                                                        | Not started.                                                                                                | M                      |
| 5 | Proof worktree `~/.cache/media-atlas-oidc/wt` (at `64cc8c988`). | Remove it after the deploy.                                                                                                                                         | Deliberately kept for the re-proof.                                                                         | S                      |

## c) NOT STARTED

- Negative-test group `mediaatlasoidc` in `scripts/negative-test-lints.sh` for the two module assertions
  (sed targets already checked for uniqueness: line 302 `issuer`, line 711 `pkceEnabled = true;`), including
  its clause in the eval-control condition.
- `flake/parts/checks/selftests.nix` comment (Leg E/F mention; a Nix edit, so parse-checked in the same batch).
- `scripts/deploy.sh` comment in `restart_media_atlas_provisioners` (why the single bounce after the provisioner
  loop is what re-binds the credential).
- Live verification after the switch (commands in f2).
- All documentation and TODO work in both repos (f10 to f15).
- The follow-ups recorded in the hand-off: OIDC e-mail allow-list, button label (cqrs-htmx#49), setup's
  "nobody holds admin" warning ignoring `AdminAuthorizer`.

## d) TOTALLY FUCKED UP

1. **The owner-facing bug is still live.** `https://map.home.lan`, "Sign in with Pocket-id" → 500. Severity:
   blocks the only intended sign-in path; the hub cannot be used at all until an account exists. Root cause in
   production: generation 1041 runs the passkey-only build with the typed-nil defect. Mitigation: none applied;
   the fix ships with the next switch.
2. **The live hub has open self-registration with one account slot.** `POST /auth/register` creates an account
   from an e-mail alone (`usermgmt/v4/http.go` lines 200 and 228-266 in the vendored tree) and sets a session
   cookie. Any LAN client can take the slot today. Severity: medium (single-user LAN app), but it decides who
   owns the account. The count of existing accounts was not verified. OIDC mode closes the route; the door
   probe's last leg proves it after the switch.
3. **The in-flight deploy of 11:02 will not switch.** Its log already carries `✗ nix flake check --no-build` and
   an eval error from a foreign file (next item).
4. **Deploys keep dying or getting blocked before the switch.** 03:38: 13 stale vendorHashes after the lock
   waves (browser-history ×2, buildflow, discordsync, erraudit, go-humanize-linter,
   golangci-lint-auto-configure, inboxclean, journal, meta, papdashboard, projects-management-automation,
   quotaboard), forced through an I/O storm and a guard trip 29 s earlier with `DEPLOY_FORCE_PRESSURE=2`, and
   the log ends mid-§11 with `deploy exited code=0` while the profile never moved. 09:02: blocked because the
   toplevel dry-run failed on another session's `infra-health` module (port 6379 missing from the port-registry
   and gatus-coverage audits, tree `e3a292b`). None of this is part of this task, and all of it keeps the fix
   off the host.
5. **The shared tree does not parse at report time.** `nix-instantiate --parse
   modules/nixos/desktop/pastebot-parity-audit.nix` → rc=1 (`undefined variable 'or'`, line 171; the deploy's
   eval saw a `syntax error` at line 158 four minutes earlier, so the file is being edited right now). This is
   the fleet-wide fuse from AGENTS.md: every evo-x2 eval from the shared tree fails until that session lands
   its edit. Not my file; not touched.
6. **A stale-proof hazard:** my probe's issuer leg depends on Pocket ID's current behavior (302 to
   `/interaction?…` on acceptance, 302 to `/interaction/error?error=…` or an OAuth error redirect on
   rejection), probed live on 2026-12-07. A Pocket ID upgrade that changes the error shape would need the one
   `case` in the lib updated.

## e) WHAT WE SHOULD IMPROVE

| # | Pattern                                                                                      | Impact                                                                                                                | Suggested fix                                                                                                                                                                                              |
| - | -------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1 | Tooling polish ahead of the user's outage.                                                   | Eight more hours of a 500 on the sign-in button.                                                                      | When a proven fix for a live user-facing failure is in tree, the deploy attempt is the next action; probe and fixture work follows it.                                                                     |
| 2 | The eval proof is pinned to a rev, the deploy runs from a moving HEAD.                       | A proof can silently cover another tree than the one that deploys.                                                    | Re-run the single `nix eval … drvPath` equality against the running system from a frozen worktree right before firing.                                                                                     |
| 3 | A deploy that fails its battery can log `deploy exited code=0` (03:38).                      | A reader of the exit line believes the deploy succeeded.                                                              | Check how the wrapper derives the status when the run ends mid-battery; queue row (f18).                                                                                                                   |
| 4 | Lock waves re-stale vendorHashes and §11 stops every deploy until they are repaired by hand. | Three attempts in eight hours, none switched.                                                                         | `scripts/fod-hash-diff.sh <log> --apply` on the 03:38 log before the next attempt (f19); the daemon commits lock waves with `--no-verify`, so nothing repairs them at commit time.                         |
| 5 | One session's half-landed Nix edit stops every eval for everyone.                            | Fleet-wide, minutes to hours.                                                                                         | Already documented as the fuse; develop forced-file edits in a throwaway worktree with a parse check in the same batch (that session's job, f20).                                                          |
| 6 | State-changing probes in the post-deploy battery.                                            | A probe that could create an account on a one-slot hub.                                                               | Keep the rule now encoded in the lib: a probe that must observe a mutating route sends a request that route must reject before any service call. Worth one paragraph in `docs/agents/monitoring.md` (f29). |
| 7 | Mutation legs raise battery runtime from 15 s to 77 s.                                       | Acceptable for a flake check; noticeable in the hook.                                                                 | Leg F re-runs Leg E five times. If the check gets slower, gate Leg F behind an env var for the hook and keep it in the flake check.                                                                        |
| 8 | The same door probe fits four more Layer 1 apps.                                             | browser-history, crm, reports-system and summit-planner share the callback shape and have no issuer-acceptance check. | Generalise `media_atlas_oidc_probe` into an `oidc_door_probe` with a route table (f26).                                                                                                                    |

## f) Things to get done next (ranked by impact)

| #  | Task                                                                                                                                                                                                                                                                                                                                                  | Impact   | Effort | Category      |
| -- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------ | ------------- |
| 1  | Land a switch that carries the wiring: wait for the 11:02 holder to end and the foreign parse error to clear, then `scripts/deploy-when-quiescent.sh --fire` (never a second holder).                                                                                                                                                                 | Critical | S-M    | Bug           |
| 2  | Live verification after the switch: both production probes (`live-door.sh`) rc=0; `journalctl -u media-atlas` shows the OIDC login mode; `journalctl -u pocket-id-provision` shows client `media-atlas` created; `sudo ls -la /var/lib/pocket-id/client-secrets/media-atlas` (0640, pocket-id); deploy log carries `PASS media-atlas Pocket ID door`. | Critical | S      | Bug           |
| 3  | Owner's first login with Pocket ID at `https://map.home.lan` (the first login creates the single account; admin by `lars@larsartmann.cloud`).                                                                                                                                                                                                         | Critical | S      | Feature       |
| 4  | Before that login: read the account count in `/var/lib/media-atlas/atlas.db` and remove a junk account if the open window was used.                                                                                                                                                                                                                   | High     | S      | Bug           |
| 5  | Confirm the gatus endpoint "MediaAtlas Pocket ID sign-in" exists and is green after the switch.                                                                                                                                                                                                                                                       | High     | S      | Quality       |
| 6  | Negative-test group `mediaatlasoidc` (issuer drift, PKCE off, comment control) and run `CASES=mediaatlasoidc bash scripts/negative-test-lints.sh`.                                                                                                                                                                                                    | High     | M      | Quality       |
| 7  | From a frozen worktree at the deploy rev: `nix build .#checks.x86_64-linux.post-deploy-probe-selftest .#checks.x86_64-linux.deadnix .#checks.x86_64-linux.statix --no-link`, then `nix flake check --no-build`.                                                                                                                                       | High     | M      | Quality       |
| 8  | `bash scripts/test-deploy-pipeline.sh` (group F pins the media-atlas provisioner batch).                                                                                                                                                                                                                                                              | High     | S      | Quality       |
| 9  | Batch-repair the 13 stale vendorHashes from the 03:38 deploy log.                                                                                                                                                                                                                                                                                     | High     | M      | Bug           |
| 10 | `docs/services/media-atlas.md`: Pocket ID wiring, credential path, rotation bounce, verification commands, first-login provisioning, rollback.                                                                                                                                                                                                        | High     | M      | Documentation |
| 11 | Look at the 03:38 `deploy exited code=0` line (battery had 13 ✗, log ends mid-§11, no switch).                                                                                                                                                                                                                                                        | Medium   | S-M    | Bug           |
| 12 | `docs/agents/sso-dns.md` Layer 1 table: add MediaAtlas.                                                                                                                                                                                                                                                                                               | Medium   | S      | Documentation |
| 13 | `CHANGELOG.md` (SystemNix) and the media-atlas CHANGELOG entry (Fixed: dead Pocket ID button on a passkey-only hub).                                                                                                                                                                                                                                  | Medium   | S      | Documentation |
| 14 | `docs/todo/services.md` rows near 1350-1356 and their queue twins: wire-Pocket-ID row, open-registration `[decision]` row (closed by OIDC mode once live), verify-after-deploy row, warm-up budget row.                                                                                                                                               | Medium   | S      | Documentation |
| 15 | media-atlas repo: plan execution note (M11 Pocket ID half done SystemNix-side), TODO_LIST, status report and INDEX.                                                                                                                                                                                                                                   | Medium   | S      | Documentation |
| 16 | Queue: OIDC e-mail allow-list, so only the owner's Pocket ID identity can take the single account slot.                                                                                                                                                                                                                                               | Medium   | M      | Feature       |
| 17 | `flake/parts/checks/selftests.nix` comment for Leg E/F (Nix edit with a parse check in the same batch).                                                                                                                                                                                                                                               | Low      | S      | Documentation |
| 18 | `scripts/deploy.sh` comment in `restart_media_atlas_provisioners` (credential re-bind after rotation).                                                                                                                                                                                                                                                | Low      | S      | Documentation |
| 19 | Watch item: another session is editing `dnsblockd-cert-trust.nix`. The hub's discovery trusts `SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt`; re-run the door probe after that module deploys.                                                                                                                                                    | Medium   | S      | Bug           |
| 20 | Remove the proof worktree `~/.cache/media-atlas-oidc/wt` after the switch.                                                                                                                                                                                                                                                                            | Low      | S      | Cleanup       |
| 21 | Float the media-atlas lock to upstream HEAD `268045e` deliberately (vendorHash check first); today it is `cec668d`.                                                                                                                                                                                                                                   | Low      | S      | Feature       |
| 22 | Rotation drill: confirm a rotated `media-atlas` secret restarts the hub once and the credential re-binds.                                                                                                                                                                                                                                             | Medium   | M      | Quality       |
| 23 | Generalise the door probe to the other Pocket ID apps (browser-history, crm, reports-system, summit-planner).                                                                                                                                                                                                                                         | Medium   | M      | Quality       |
| 24 | `docs/agents/monitoring.md`: one paragraph on mutation-proof probes.                                                                                                                                                                                                                                                                                  | Low      | S      | Documentation |
| 25 | Queue: button label "Pocket-id" (cqrs-htmx#49).                                                                                                                                                                                                                                                                                                       | Low      | S      | Feature       |
| 26 | Queue: setup's "nobody holds admin" warning ignores `AdminAuthorizer` (cqrs-htmx upstream).                                                                                                                                                                                                                                                           | Low      | M      | Bug           |
| 27 | `infra-health` module (foreign): port 6379 audit exemptions so the toplevel dry-run is green again.                                                                                                                                                                                                                                                   | High     | S      | Bug           |
| 28 | `docs/status/README.md` live-pool row for this report (done with the report) and the harvest of f16, f23, f25, f26 into `docs/todo/services.md` (at most three new rows a session).                                                                                                                                                                   | Medium   | S      | Documentation |
| 29 | Re-rank the NOW block of `TODO_LIST.md`: this fix belongs in it until it is live.                                                                                                                                                                                                                                                                     | Medium   | S      | Documentation |
| 30 | Owner decision on access rule (see g2) before the first login if the answer is an allow-list.                                                                                                                                                                                                                                                         | Medium   | -      | Decision      |

**Harvest note:** the rows above are deliberately not harvested into `TODO_LIST.md` and `docs/todo/services.md`
in this session, because the instruction was to write this report and then wait. f16, f23, f25 and f26 are new
rows (library `docs/todo/services.md`, tags `[ready]` for f16 and f23, `[decision]` for f25); f1 to f15 close
or annotate rows that already exist near `docs/todo/services.md:1350`.

## g) Questions I cannot answer myself

1. **Containment until the switch lands.** The live hub accepts a self-registration from any LAN client and has
   one account slot. If the deploy stays blocked, do you want `media-atlas.service` stopped until the OIDC
   generation is live (the hub is unusable for sign-in anyway), or left running?
2. **Access rule.** With `--auth-max-users 1`, the first Pocket ID identity to sign in takes the account and
   every other identity is refused. Is "first login wins" the rule you want, or should an e-mail allow-list
   exist before anyone signs in? I can build the allow-list, but not decide the household rule.
3. **The deploys of 03:38 and 11:02.** Were both yours? The 03:38 one was forced through an I/O storm and a
   guard trip 29 s earlier and never switched; knowing whether that force was deliberate decides whether
   "force again once the tree parses" is an acceptable next step for me, or whether I must wait for a calm
   window.

## Noticed beyond this task (not investigated)

- I/O storm at 03:38: `I/O PSI some avg10 = 67.90%` with `nvme1n1` at 102.5 % busy, the memory-emergency
  guard tripped 29 s before the forced deploy.
- A second household device (192.168.1.22) hit the dead button at 05:38:20.
- Twenty dirty paths in the shared tree at report time, among them `flake/parts/packages.nix`,
  `lib/lars-packages.nix`, `scripts/doc-freshness-check.sh` (deleted) and eight service modules.
