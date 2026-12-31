# Home Assistant signs in through Pocket ID: rehearsed, deployed as generation 1049, the owner's first sign-in is open

**Session:** 2026-12-13 (research from the morning) to 2026-12-14 05:49 CET, evo-x2.
**Task (the owner's words):** "Can you make Home Assistant work with Pocket ID?"
**Outcome in one line:** `https://hass.home.lan` now hands its login page to Pocket ID (live since generation 1049, deployed 04:17 to 04:48 on 2026-12-14); what is left is the owner's first sign-in with the passkey, which no agent can do.

Self-review: every "live" claim below was read from the host after the deploy unless it says otherwise. Two things this session did not verify are named in section b.

**Update 2026-12-14 11:20 (read from the host; the text below this block is the 05:49 snapshot and is not rewritten):**

- **The owner signed in** ("the login via Pocket ID seemed to have worked", about 07:35). The auth store shows the link that only a completed sign-in creates: user `Lars` (owner, `system-admin`) carries the `homeassistant` credential and an `auth_oidc` credential. Sections b and 5 item 1 and question 1 are closed.
- **The Gatus check was red for three hours and is green now.** Its first form expected a 302, and Gatus follows a 302 to its own host over https and fails: one Discord alert went out at 04:30:01. The second form probes `/auth/oidc/callback` and expects 400 (404 means the component is not loaded). It has been live since the Gatus restart at 07:40:47 (a raw switch of another session; in every profile generation from 1050 on). Gatus's own database: 104 of 104 stored results from 09:13 to 10:56 succeeded, status 400. Sections b item 2 and 5 item 4 are closed.
- **Five more deploy attempts by other sessions until 10:40:** 06:58 (exit 12, the guard-trip gate), 09:00 and 09:23 (exit 3), 09:53 (exit 1), 10:21 (exit 3, switched and anchored as generation 1052, "Home Assistant sign-in" PASS at line 823). This session did not read what the exit-3 codes stand for.
- **The queue row "Home Assistant: deploy Pocket ID sign-in and verify it live" is gone** (removed at 10:57, `1c4118b4e`, by the other instance's session), and the runbook's **Live** line names the Gatus state. Sections b, c, 5 item 3 and item 4's first half are therefore closed by that session; this session added no queue row (section c keeps its reason).
- **Cleanup done:** my three worktrees under `~/.cache/hass-oidc/` are removed (their diffs are kept as `stale-base.patch`, `wt2.patch`, `wt3.patch` in `~/.cache/hass-pocket-id/proof/`), and every scratch root is gone (`/var/tmp` refused the trash for one root-owned directory, so it was moved under `/var/lib` and deleted there; 16 earlier ones were trashed). Section b item 3 and 5 items 5 and 6 (my half) are closed.
- **Still open for the owner:** change the break-glass password (agent-generated, section 5 item 2), question 2 (keep that password account or not), and the other instance's worktrees under `~/.cache/home-assistant/` (question 3; that session was still writing there at 10:48).

## 1. What the user gets

- Open `https://hass.home.lan`. The login page no longer asks for a Home Assistant password: it redirects to Pocket ID, the passkey signs in, and Home Assistant opens as `lars` (owner, admin).
- The first sign-in does one extra thing: it links the Pocket ID user `lars` to the owner account. Until that first sign-in the link does not exist yet (it is created by that sign-in).
- Another Pocket ID identity is denied (a 403 page, journal line `Denied OIDC login for subject`), never given an account.
- The break-glass login stays: `https://hass.home.lan/?skip_oidc_redirect=true` shows Home Assistant's own password page. That password is the one from 2026-12-13 (`~/.config/home-assistant/owner-account.txt` on evo-x2).

## 2. How it works (what was built)

Home Assistant 2026.12 has no OpenID sign-in of its own and takes none from a custom integration, so the `auth_oidc` custom component (hass-oidc-auth 1.4.0, `pkgs.home-assistant-custom-components.auth_oidc`) takes over the login page. It runs the code flow with PKCE against Pocket ID and then finishes Home Assistant's own login for the linked account.

| Part                                                                                                                                                       | Where                                                                                                                           | State                                                                                                             |
| ---------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| Options `services.home-assistant.pocketId.{enable,clientId}` (default on, `home-assistant`)                                                                | `modules/nixos/services/home-assistant.nix`                                                                                     | in tree                                                                                                           |
| YAML `auth_oidc`: public client, discovery `https://auth.<domain>/…`, `default_redirect`, `require_existing_user`, `automatic_user_linking`, `force_https` | same                                                                                                                            | in tree; the build-time config gate validates the key (it rejected my first render: `clientId` is not a YAML key) |
| The component in the unit (`customComponents`) and linked into the config gate's scratch dir                                                               | same                                                                                                                            | in tree                                                                                                           |
| Pocket ID client in the registry entry: public, PKCE, callback `https://hass.home.lan/auth/oidc/callback`                                                  | same, `services.integration.home-assistant.oidc`; `null` when the sign-in is off                                                | in tree, registered by the provisioner at the deploy                                                              |
| Four eval assertions: client registered as declared, component present, YAML `client_id` equals the registered one, no `auth_providers` list in YAML       | same                                                                                                                            | in tree, negative legs in `scripts/negative-test-lints.sh`                                                        |
| Gatus "Home Assistant Sign-in" (`/auth/authorize` must answer 302 to the component's welcome route)                                                        | same                                                                                                                            | in tree                                                                                                           |
| Post-deploy smoke "Home Assistant sign-in" (same route through the loopback port with Caddy's headers)                                                     | `scripts/post-deploy-check.sh`                                                                                                  | in tree; passed in the deploy                                                                                     |
| Runbook, domain language, registry matrix (3 checks), features, README and domain-language Gatus count 352                                                 | `docs/services/home-assistant.md`, `docs/DOMAIN_LANGUAGE.md`, `docs/agents/integration-registry.md`, `FEATURES.md`, `README.md` | in tree                                                                                                           |

The vHost stays plain. This is layer 1 (native OIDC): a `protectedVHost` on top would be two auth layers on one subdomain, and `oidcBehindForwardAuth` refuses that at eval.

## 3. Evidence

### Rehearsal before the deploy (2026-12-13, 22:03 to 22:25)

A scratch Home Assistant in the unit's sandbox shape (the live unit's sandbox keys: `NoNewPrivs=1`, `CapEff 0000000000003000`), the deployed package with the new `PYTHONPATH`, the rendered `configuration.yaml`, the component linked as the unit links it, an auth store in the live one's shape (`lars`, owner).

| Case                                                           | Result                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| -------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Pocket ID user `lars` signs in, against a mock OpenID provider | `/auth/authorize` 302 to `/auth/oidc/welcome`, 302 to `/auth/oidc/redirect` (200, a script), on to the provider with `code_challenge_method=S256`, the https callback and `scope=openid profile groups`; back on `/auth/authorize` (200); `/auth/providers` then offers "Pocket ID"; login flow `create_entry`; `/auth/token` 200; the websocket's `auth/current_user` answers `Lars`, owner and admin, credentials `homeassistant` and `auth_oidc`; the store on disk carries the `auth_oidc` credential under the owner's id |
| The same user a second time                                    | the same, signed in as `Lars`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| Another identity (`someone-else`)                              | 403 "Oops!", journal `Denied OIDC login for subject`, not signed in                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| `…skip_oidc_redirect=true`                                     | 200, Home Assistant's password page                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| The real Pocket ID, from inside the sandbox                    | discovery 200 in 0.03 s; the component sends the browser to `https://auth.home.lan/authorize` with the eight parameters of the code flow; before the deploy Pocket ID answered `302 …/interaction/error?error=The+requested+OAuth+2.0+Client+does+not+exist.`                                                                                                                                                                                                                                                                  |

Pocket ID's users are `lars` and one static API user (read from its database); `lars` is also the Home Assistant owner's username, which is what the automatic linking needs.

Files: `~/.cache/hass-pocket-id/proof/` (`rehearsal-mock.log`, `ha-journal.log`, `config-check.log`, the mock provider `mock_idp.py`, the browser walk `browser.py`, the runner `scratch.sh`).

Negative legs (`CASES=homeassistant,homeassistant-control`, worktree at `f6fe7ee2f` plus the change): 17 passed, 1 failed. The failure was mine and real: with the registration emptied, the eval died on `The option 'services.integration.home-assistant.oidc.name' was accessed but has no value defined` instead of the assertion. Fixed in the landed tree (the check tests each field with `?` first, and the registry entry is `null`, never an empty set, when the sign-in is off).

### Live (read 2026-12-14 05:50)

| Fact              | Reading                                                                                                                                                               |
| ----------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Deploy            | `/var/log/systemnix-deploys/2026-12-14_04-17-57.log`: exit 0 at 04:48:26 after 1829 s, `✓ Boot-entry anchored`                                                        |
| Post-deploy smoke | lines 672 to 674: PASS "Home Assistant", PASS "Home Assistant backend", PASS "Home Assistant sign-in (the login page hands the browser to Pocket ID)"                 |
| Anchor            | profile and `/run/current-system` are the same store path (generation 1049)                                                                                           |
| Unit              | `home-assistant` started 04:27:20; the journal names the custom integration `auth_oidc` and no `Setup failed`                                                         |
| Deployed YAML     | `/etc/home-assistant/configuration.yaml` carries `auth_oidc:`                                                                                                         |
| Pocket ID client  | `home-assistant\|1\|1` (public, PKCE) in `oidc_clients`                                                                                                               |
| Sign-in door      | `GET /auth/authorize?…client_id=https://hass.home.lan/…` with Caddy's headers answers `302 Found`, `Location: https://hass.home.lan/auth/oidc/welcome?redirect_uri=…` |
| Break-glass page  | the same with `skip_oidc_redirect=true` answers `200`                                                                                                                 |

Not read by this session: the Gatus result of "Home Assistant Sign-in" (the Gatus API answered 401 to an anonymous read; the deploy smoke probes the same route), and the first real sign-in (needs the owner's passkey).

### Who built what

Two instances of this conversation worked on the task at the same time for about three hours without knowing of each other. I found the second one at 01:4x on 2026-12-14 through its worktrees (`~/.cache/home-assistant/wt13`, `wt15`) and its harness log. Its change was the same design with three things better (the registry entry `null` instead of an empty set when the sign-in is off, two more assertions, a Gatus pattern without `?`), and it adopted my field-safe client check. It landed the change in the shared tree at 02:3x; the daemon committed it at 03:37 (`1f12ac09c`); the deploy followed at 04:17. I stopped my own port when I saw it land and switched to reading the result. What I contributed: the research, the sandbox rehearsal with the mock provider and the real Pocket ID, the smoke probe against a scratch instance (and its negative control on the live password page), the first legs run that exposed the empty-set eval error, and the review above.

## 4. Status by the owner's five groups

### a) Fully done

1. Research: why Home Assistant 2026.12 cannot sign in through Pocket ID by itself, and what the custom component does (state cookie, linking by username, denial of unknown identities).
2. The design: native OIDC (layer 1), public client with PKCE, plain vHost, owner-only sign-in by username linking, password kept as the break-glass login.
3. The rehearsal in the unit's sandbox: the whole chain against a mock provider, the denial case, the password page, and the real Pocket ID discovery from inside the sandbox.
4. The config gate proved itself twice: it rejected a wrong YAML key of mine, and its control builds green with the component linked.
5. The module, the registry client, the assertions, the Gatus check, the post-deploy smoke, the negative legs and the docs are in tree and committed.
6. Deployed as generation 1049, anchored, smoke green; the Pocket ID client is registered; the live sign-in door redirects.
7. Scratch cleanup: 16 of 18 scratch directories trashed (`sudo gio trash` works under `/var/lib`); the scratch units are stopped.

### b) Partially done

1. **The owner's first sign-in.** The link between the Pocket ID user and the owner account is created by that sign-in. Everything before it is proven live; the sign-in itself and the dashboard after it are not. The queue row in `docs/todo/services.md` ("Home Assistant: deploy Pocket ID sign-in and verify it live") is still `[blocked:deploy]`, which is now the wrong tag: the deploy happened, the owner's sign-in is what is left.
2. **Gatus "Home Assistant Sign-in"**: rendered and deployed; its first results were not read (anonymous API read is 401).
3. **Two empty scratch roots** under `/var/tmp` (`hass-oidc-scratch-1797194494`, root-owned, and `…-1797194720`) from the two failed first runs: `gio trash` refuses `/var/tmp`, `rmdir` refuses because each holds an empty `config/`. tmpfiles ages them out; or `sudo rmdir` both directories.

### c) Not started

1. Nothing in the task itself.
2. Harvest of this report's follow-ups into `TODO_LIST.md` and the domain library. Deliberately not harvested at authoring time: the other instance's session and two more sessions were editing `docs/todo/services.md` and the queue tonight (three harness runs and several hand-made commits between 00:39 and 03:37), and the intake rule caps a session at three new queue rows. Section f names each candidate row with its proposed tag.

### d) What went wrong (mine)

1. **I did not notice the twin for about three hours.** Both instances researched, built, rehearsed and ran legs in parallel, under an I/O storm where every eval counts. I stopped my second legs run the moment I saw it.
2. **I worked on a stale base for half the session.** My worktree was at `08ac29cb4`; HEAD had moved 81 commits and the Home Assistant module by 322 lines (another session had finished onboarding and the dashboard). The summary I resumed from said the owner account did not exist, so I designed and wrote an onboarding provisioner that was already moot. Caught by re-reading the live `/auth/providers` and the auth store.
3. **Five defects in my own first render, each caught by a proof and not by reading:** `pkgs.writers.writeShellApplication` (the repo uses the top-level name), the YAML key `clientId` (caught by the config gate), `lib.optionalAttrs` for the registry client, which would have broken the eval the moment someone switched the sign-in off (caught by my own negative leg), `?` inside a Gatus `pat()` (the lint refuses it), and an unsaved field access in the client check.
4. **A restore that did not restore.** After a mutation I re-inserted a deleted line with `sed`; the count showed it had not worked, and I re-did it with the edit tool. The count is what saved it.
5. **Wasted probes:** a live probe with `client_id=x` (answered 200, my fault, not the component's); an anchor check that compared a generation link with a store path and printed UNANCHORED until I compared resolved paths; one `git status` without a path filter that printed 240 lines.
6. **Six rehearsal runs before the first result:** `sudo` resolved to the non-wrapper without `/run/wrappers/bin` on PATH, a root-owned scratch directory, the mock's port taken by my own earlier mock, the component not yet set up when the first probe ran, and a scratch root under `/var/tmp`, which `PrivateTmp=yes` hides from the unit.
7. I read the Gatus count into the domain language before measuring it (352 was right; the twin's `doc-counts` control said so).

### e) What to improve

1. **Twin detection after an interruption.** The tombstone rule covers plan files. A session resumed with "the previous session was interrupted" should first look for a sibling's worktrees and cache directories on its own topic (`ls -dt ~/.cache/*/<topic>*`) and for its own harness processes in `pgrep`, before it repeats a step. One `ls` would have saved this session three hours of duplicate evals.
2. **Re-verify the premises of a resumed summary against the host first** (onboarding state, the auth store, HEAD), not after the first design is written.
3. **Scratch roots for a unit with `PrivateTmp=yes` belong under `/var/lib/<topic>-scratch-*`**, never `/tmp` or `/var/tmp`; trash them with `sudo gio trash`.
4. **The Gatus API needs a token even on loopback**; a post-deploy read of one check's result should go through the script that already has it, or the smoke line is the evidence.
5. The owner's break-glass password was generated by an agent session and never typed. With Pocket ID as the sign-in it is the only local secret of this instance; see question 2.

## 5. Next (ranked)

1. Owner: open `https://hass.home.lan`, sign in with the passkey, confirm the dashboard opens as `lars` (about one minute).
2. Owner: change the break-glass password under Profile once signed in (it was agent-generated).
3. Retag the row "Home Assistant: deploy Pocket ID sign-in and verify it live" in `docs/todo/services.md` to `[blocked:user]` with the owner's sign-in as the only open step; tick it after that.
4. Read the Gatus result of "Home Assistant Sign-in" once (one minute after any Gatus page) and confirm it is green.
5. Remove the two empty scratch roots under `/var/tmp`.
6. Remove my worktrees: `git worktree remove --force` for `/home/lars/.cache/hass-oidc/wt`, `wt2`, `wt3` (each carries an uncommitted copy of the change) and the twin's `wt13`, `wt15` under `~/.cache/home-assistant/` once its session is over.
7. Decide whether `~/.cache/hass-pocket-id/` and `~/.cache/hass-oidc/{src,v140}` (the component and frontend sources of the research) stay as evidence or go.
8. Tighten the leg `oidc-component-unlinked` to the gate's exact report line (it matches on `auth_oidc` alone today).
9. Add the "am I a twin?" check of e1 to AGENTS.md "Session Discipline" (owner's call).
10. Add a scratch rule to the Home Assistant runbook's traps (section e3).
11. A second person's access: needs a Home Assistant account first, made with that person's Pocket ID username (the component's `create_persons` path stays off by `require_existing_user`). Only if wanted.
12. The component is a custom integration outside Home Assistant's support; pin a look at each Home Assistant bump in the nixpkgs lock (the existing `[watch]` row for 2026.12.2 can carry one sentence).
13. Decide whether the local password account should be disabled altogether (the component documents how); with it, Pocket ID down means Home Assistant is closed.
14. Sign-out: `https://hass.home.lan/logout` ends the Home Assistant session, not the Pocket ID one; say so in "How to use it" if the owner wants it.
15. Long-lived tokens and the script token of this instance keep working unchanged (they are not bound to the sign-in path); nothing to do, noted so nobody "fixes" it.
16. The backup question for `/var/lib/hass` (existing `[decision]` row) now also covers the `auth_oidc` credential link.

## 6. Questions for the owner

1. Did the first sign-in at `https://hass.home.lan` work (passkey, then the dashboard as `lars`)? I cannot do a passkey sign-in, and the link between the Pocket ID user and the owner account is created only by that sign-in.
2. Should the local password account stay as the break-glass login (my choice, because Pocket ID down would otherwise close Home Assistant), or should it be disabled so that Pocket ID is the only way in?
3. Is the other instance of this conversation (worktrees under `~/.cache/home-assistant/`) still running on your side? If not, I remove its worktrees with mine.
