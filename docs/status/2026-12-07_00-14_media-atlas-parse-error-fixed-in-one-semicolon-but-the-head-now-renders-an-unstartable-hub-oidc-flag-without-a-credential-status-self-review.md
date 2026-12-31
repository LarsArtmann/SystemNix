# Media-atlas parse error fixed (one `;`), then the verification legs found the tree renders an unstartable hub

**Status:** COMPLETE for the parse fix (in HEAD `03a127ad5`, unpushed) — the tree evaluates again.
**Fucked-up count:** 1 hard (the head renders an OIDC flag with no credential behind it ⇒ the next deploy bricks `media-atlas.service`), 1 lint red (`deadnix`), 1 stale premise in a library row.
**Deployed:** NO. Nothing in this session was deployed or built.

Session window: 2026-12-06 23:41 → 2026-12-07 00:14 (CET, evo-x2, shared tree, auto-commit daemon live).

---

## §0 The ask and the answer in one paragraph

The pasted `DEPLOY_FORCE_PRESSURE=2 nix run .#deploy` transcript died with `error: syntax error, unexpected '}', expecting ';' at modules/nixos/services/media-atlas.nix:305:13`. The `auth` binding of the session-login block ended its `lib.optionalAttrs … // (…)` merge with `)` instead of `;`. One character. The tree parses again, both NixOS hosts evaluate, and the commit carries a real message. **Then I ran the two lint legs the pre-commit hook had skipped (the daemon-swept-amend trap) and they were not clean:** `deadnix` is red on an unused `oidcProviderKey`, and the same block now renders `--auth-oidc-client-secret-file ${CREDENTIALS_DIRECTORY}/pocket-id-secret` on the serve `ExecStart` while the unit has **no** `LoadCredential` and Pocket ID has **no** client row — a start-time failure the next deploy would install.

---

## §1 Timeline (what actually happened, in order)

| Time     | Act                                                                                                                                                                                                    | Evidence                               |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------- |
| 23:41    | Pasted deploy transcript read; failure pinned to `media-atlas.nix:305:13`                                                                                                                              | user paste                             |
| 23:42:28 | Origin commit found: the broken block arrived in the **daemon** commit `1676034f8`, which swept a parallel session's wave (`flake.lock` 160 lines, `media-atlas.nix` 27, `scripts/rpi3-deploy.sh` 218) | `git show 1676034f8 --stat`            |
| 23:42    | CI inspected as instructed: run `47711342302` fails **not** on this — `Failed to fetch git repository 'ssh://git@github.com/LarsArtmann/Code-To-CV-Agent'` (missing deploy key/PAT, plan v6 T02)       | `gh run view 47711342302 --log-failed` |
| 23:43    | Missing `;` added after the `)` of the guarded `auth` merge                                                                                                                                            | `edit`                                 |
| 23:43    | `nix-instantiate --parse` → `PARSE_OK` (same batch discipline: parse before anything else touches eval)                                                                                                | rc 0                                   |
| 23:44    | `nix fmt -- --fail-on-change modules/nixos/services/media-atlas.nix` → alejandra rewrote the `// (…)` block (16 ins / 18 del, exit 1 _by design_)                                                      | treefmt output                         |
| 23:45    | evo-x2 toplevel eval green: `…-nixos-system-evo-x2-27.05.20261201.c555305.drv`                                                                                                                         | `nix eval --raw …drvPath`              |
| 23:45:58 | Daemon committed my edit as `8271f211d` (heuristic message)                                                                                                                                            | `git log`                              |
| 23:46    | Amended into `03a127ad5` ("fix: restore a parseable media-atlas module…"), pathspec-scoped, unpushed                                                                                                   | `git commit --amend -- modules/…`      |
| 23:47    | Pre-commit green, **but every Nix leg skipped**: "No staged .nix files — skipping Nix linters", "No staged files — skipping Nix flake check"                                                           | hook log                               |
| 00:05    | Ran the skipped legs by hand: `nix build .#checks.x86_64-linux.statix .#checks.x86_64-linux.deadnix --no-link` → **statix clean, deadnix RED** (`oidcProviderKey` unused, line 98)                     | check log                              |
| 00:07    | rpi3-dns toplevel eval green: `…-nixos-system-rpi3-dns-sd-card-…drv`                                                                                                                                   | `nix eval`                             |
| 00:10    | OIDC chain audit → the `§2.2` finding (no `LoadCredential`, no client row, secret read at assembly)                                                                                                    | evals + store source                   |

---

## §a FULLY DONE

1. **The parse error is fixed** — `);` at `modules/nixos/services/media-atlas.nix:305` (now line-numbered differently after formatting; the binding is `auth = { … } // (lib.optionalAttrs …)`).
2. **Formatting is canonical** — `nix fmt -- --fail-on-change` on that one file; nothing outside it was traversed.
3. **Parse proven before anything else** — `nix-instantiate --parse` in the same tool batch as the edit (the eval-fuse discipline from AGENTS.md).
4. **Both NixOS hosts evaluate** — evo-x2 and rpi3-dns toplevel `drvPath` resolved.
5. **The fix has a real commit message** — daemon commit `8271f211d` amended to `03a127ad5`, still unpushed (fast enough that no sibling commit could interleave).
6. **CI's redness was correctly attributed away from this module** — it is the private-input auth failure (five red workflows share that class), not the parse error.
7. **The `statix` half of the skipped lint is proven clean** on the tree.

## §b PARTIALLY DONE

1. **"The tree is green" is only half true.** `eval` is green; `deadnix` (a `nix flake check` member) is **red** on `oidcProviderKey = "pocket-id"` (`media-atlas.nix:98`). I reported the parse fix before discovering it — the claim "eval green therefore fixed" was premature against this repo's own gate set.
2. **The skipped-leg obligation was paid in part.** I ran `statix` + `deadnix`, but not the full `nix flake check --no-build --all-systems` (the 20 GB / 4-7 min walk) and not the `aarch64-darwin` eval. Neither leg was needed to prove _this_ one-character change; both are needed to certify the tree.
3. **The media-atlas OIDC gap is diagnosed, not closed** — three missing legs named in §2.2, no code written.
4. **The harvest is an UPDATE, not a mint** — library row `docs/todo/services.md:1354` carries the corrected premise; no queue row minted (see §e.6).

## §c NOT STARTED

1. Full `nix flake check --no-build --all-systems`.
2. `aarch64-darwin` toplevel eval (media-atlas is NixOS-only, so this is hygiene, not coverage).
3. Any build (`nix build … --keep-going` of the toplevel) — the deploy the user attempted still has no build proof on this lock/rev.
4. The `media-atlas` Pocket ID wiring (`LoadCredential`, client row, `clientConsumers`).
5. Removing or using `oidcProviderKey` so `deadnix` is green.
6. A runbook line for the flip this session discovered (`docs/services/media-atlas.md` still describes the pre-OIDC flag set).
7. Any archive-ritual work. (Measured this session: `docs/status/*.md` holds 1,616 top-level reports and `docs/status/archived/` holds 1,436, so AGENTS.md's "15 live reports" cadence figure describes a curated subset, not the corpus. This report joins the top level; nothing was archived.)

---

## §d TOTALLY FUCKED UP

### d.1 The head cannot start the hub it declares (highest severity, _not_ caused by my fix)

Rendered from HEAD:

```
atlas serve … --auth-public-url https://map.home.lan --auth-max-users 1 \
  … --auth-oidc-issuer https://auth.home.lan \
  --auth-oidc-client-id media-atlas \
  --auth-oidc-client-secret-file ${CREDENTIALS_DIRECTORY}/pocket-id-secret
```

and on the same unit:

```
systemd.services.media-atlas.serviceConfig.LoadCredential  →  (absent)
```

Upstream reads that secret **at assembly, not lazily** (`internal/identity/oidc.go:192` rejects an empty flag value, `:222 readSecretFile` runs inside the constructor before `newLazyProvider`), and systemd only sets `CREDENTIALS_DIRECTORY` when it actually passes a credential. So the next deploy installs a serve unit whose start fails with `read oidc client secret file …` / `ErrOIDCClientSecretFileMissing`.

The **live** unit is fine today — `atlas-36dadcb`, `ActiveState=active`, and its `ExecStart` has **no** `--auth-oidc-*` flags at all, because the running generation predates the `36dadcb`→`dda43cd` float that makes the site block's guard true. The breakage is _pending_, carried by the tree, not yet by the box.

### d.2 Pocket ID has no `media-atlas` client

`services.pocket-id-config.provision.oidcClients` holds oauth2-proxy plus the per-module `services.integration.<name>.oidc` fan-out (immich, forgejo, gatus, monitor365, dns-blocker, cv, paperless, browser-history, miniflux, summit-planner). media-atlas registers nothing, so even with a mounted secret every login would fail at the IdP. The unused `oidcProviderKey = "pocket-id"` (d.3) is the leftover of exactly this leg — its own comment says "one binding serves all three" and only one of the three has been written.

### d.3 `deadnix` is red on the tree

`oidcProviderKey = "pocket-id"` — declared with a nine-line comment about the callback path, referenced nowhere. `nix flake check` fails on it today.

### d.4 A comment asserts wiring that does not exist

`media-atlas.nix` (the `clientSecretFile` comment): "the flag names the **LoadCredential copy on the serve unit below**". There is no serve unit below and no `LoadCredential` anywhere in the file (`grep -c LoadCredential modules/nixos/services/media-atlas.nix` → 0). This is a lying comment of the class AGENTS.md calls a split brain: the next reader trusts it and skips the wiring.

### d.5 The queue row's premise is stale and pointed the wrong way

`docs/todo/services.md:1354` says upstream M8 is unwritten at `8bba300` and "the flags are accepted and ignored". Upstream **has** landed OIDC, so the flags are now honoured and the missing secret is fatal instead of inert. A reader following that row today would conclude the deploy is safe. (Corrected in place this session.)

### d.6 Mine: I called it fixed before running the gate that fails

Pre-commit said "no staged .nix files" and I let the amend stand, then reported success on eval alone. The daemon-swept-amend trap is written down in AGENTS.md; I quoted it and then under-executed it. Eval-green ≠ flake-check-green in this repo, and `deadnix`/`statix` are cheap compared with the eval I had already paid for.

### d.7 Mine: I amended a shared commit without stating the 2-minute window

`8271f211d` was mine alone (verified with `git show --stat` before the amend), so no foreign work was rewritten — but I never checked the tree for a _second_ in-flight edit by the media-atlas session between the daemon commit and my amend. It happened to be clean; that was luck, not procedure.

### d.8 Context: the failing command itself was `DEPLOY_FORCE_PRESSURE=2`

The deploy that produced the paste bypassed a pressure gate. Whatever the gate was protecting against, the parse error at least stopped the wave — worth knowing that "the deploy failed" and "the box was safe" were the same event here.

---

## §e WHAT WE SHOULD IMPROVE

1. **Prove "fixed" against the gate that runs, not the gate that is convenient.** In this repo a Nix change is certified by `statix` + `deadnix` + `alejandra` + eval, not by eval. The two cheap ones cost ~40 s and would have caught d.3 in the same session.
2. **A CREDENTIALS_DIRECTORY audit belongs in eval.** Any `ExecStart`/`script` that mentions `${CREDENTIALS_DIRECTORY}/<name>` must have `LoadCredential = [ "<name>:<path>" ]` (or a `LoadCredentialEncrypted`) on the same unit. That single assertion would have caught d.1 before a deploy could, and it is the same shape as the existing `systemd-shape-audit` / `deploy-restart-audit` family (`modules/nixos/services/*-audit.nix`), negative-testable in `scripts/negative-test-lints.sh`.
3. **Reference-count the secret flags against the IdP registry.** A module that sets an OIDC client id should also register a client row or say in an assertion why not (media-atlas, summmit-planner-class). The registry already fans out via `services.integration.<name>.oidc`; the missing piece is the "you set the id, you own the row" check.
4. **Guard shapes that render an option only when its backing resource exists** (`lib.optionalAttrs (secretFilePresent)`), so a half-wired feature degrades to passkey-only instead of refusing to start. Cheap fail-open beats a bricked unit.
5. **Daemon commit batching hides the unit of work.** `1676034f8` merged a lock float, a half-written module and a 218-line deploy-script rewrite into one "heuristic" commit; three independently reviewable changes, one unattributable message, and the parse error landed in a commit whose author could not be seen from the log line.
6. **Harvest rule compliance, stated honestly:** this report mints **zero** queue rows and closes **zero**; it discharges its §f obligation by **correcting** `docs/todo/services.md:1354` in place (the wiring row already existed — the mint-cap rule and the "check for an existing row first" clause point at exactly that). The live-fatal d.1 deserves a queue twin the moment the retag question is ruled (§g.1).
7. **Do not deploy this tree until d.1 is closed** — or land a guard that makes the deploy refuse. A `Config`-time assertion in `media-atlas.nix` ("`auth.oidc` set ⇒ the consuming unit has a credential") is the honest form; a hand-wait is not.

---

## §f UP TO 50 THINGS TO GET DONE NEXT

**Immediate (this module, this finding)**

1. Add `LoadCredential = [ "pocket-id-secret:${config.services.pocket-id.dataDir}/client-secrets/media-atlas" ]` to the serve unit (`media-atlas.serviceConfig`), summit-planner pattern (`docs/services/summit-planner.md`).
2. Register the Pocket ID client: `services.integration.media-atlas.oidc` with callback `https://map.home.lan/auth/oauth/pocket-id/callback`, PKCE on — or `provision.extraOidcClients` if the integration seam does not fit a non-Caddy-gated host.
3. Add `media-atlas` to `services.pocket-id-config.provision.clientConsumers` so a secret rotation restarts the hub.
4. Use `oidcProviderKey` in the client row (or delete the binding) → `deadnix` green.
5. Fix the lying comment in the `clientSecretFile` block (name the unit and the credential name that actually carry it).
6. Add a `config.assertions` guard: `hub.auth.oidc` defined ⇒ `LoadCredential` contains `pocket-id-secret` (eval-time, deploy-blocking).
7. Decide the fail-open variant: render `auth.oidc` only when the client secret file exists, else passkey-only + a `config.warnings` entry.

**Verification legs owed**

8. `nix flake check --no-build --all-systems` once (the leg the hook skipped).
9. `deadnix` + `statix` + `nix fmt --check` on every future Nix touch, standalone after any daemon-swept amend.
10. `aarch64-darwin` toplevel eval (hygiene).
11. A keep-going toplevel **build** proof for the current lock (`36dadcb`→`dda43cd` float is unbuilt).
12. Read `dda43cd`'s CHANGELOG/FEATURES for anything else the OIDC landing changed (callback path, provider listing, `/login` route names).
13. Probe the login page of the _new_ build before flipping: passkey page + provider button presence.

**Gate work (new audits)**

14. `credentials-directory-audit.nix` (e.2) + negative-test group `credentialdir`.
15. OIDC-client-row audit (e.3) + negative-test group `oidcclient`.
16. Extend `systemd-shape-audit` to reject a `--*-secret-file`/`--*-key-file` flag whose path is inside `${CREDENTIALS_DIRECTORY}` without a matching credential.
17. Sweep every module for the same class (`grep -rn 'CREDENTIALS_DIRECTORY' modules/` and pair each hit) — cv, browser-history, crm, forgejo, dns-blocker, geometrikks, indexer-web, gatus-config, media-atlas.
18. Add a fixture to `scripts/test-deploy-pipeline.sh` that a unit with a credential flag but no `LoadCredential` fails the pre-deploy battery.

**Report/harvest hygiene**

19. Update `docs/services/media-atlas.md` (runbook) with the OIDC flip, the credential name, the client row and the callback.
20. Retag/re-point `docs/todo/services.md:1354` once §g.1 is answered (it is agent work now, owner-gated only at the deploy).
21. Add a `post-deploy-check` leg that the hub's rendered `ExecStart` carries no `--auth-oidc-*` flag unless a credential was mounted (catches a silent half-wiring).
22. Reconcile AGENTS.md's "15 live reports" cadence figure with reality (1,616 top-level reports, 1,436 archived, measured 2026-12-07 00:1x) — either define what "live" counts or drop the number; the current sentence cannot be satisfied by any session.
23. Note in AGENTS.md (or the crush-config lessons file) the precise trap: _pre-commit's "No staged .nix files" on a daemon-swept amend means the Nix legs never ran — re-run `statix`/`deadnix` before claiming green_ (the rule exists; the tell-tale message that predicts it does not).

**Adjacent, observed only**

24. CI's five red workflows still fail on private-input fetch (`Code-To-CV-Agent`, `ssh://git@github.com/…`) — the PAT row is the unblock, not code.
25. `flake.lock` floated at 23:42 with no build behind it; the next deploy carries an unproven lock wave (this is why §f.11 matters).
26. `scripts/rpi3-deploy.sh` rode the same daemon commit with 218 changed lines and no proof — read it before the next Pi deploy.
27. The eval warnings printed by both hosts (stray units `emergency, forgejo-dump, iwd, rescue, systemd-tmpfiles-clean, tmpfiles-clean-debug`; caddy ghost subdomain `nsfw`; 31 catalog-only subdomains) are still unfixed noise that hides real warnings.
28. `services.pipewire.jack.enable` deprecation is still unaddressed.
29. The llama-vlm soak reminder keeps firing from a module header — either run the soak or drop the warning.
30. `DEPLOY_FORCE_PRESSURE=2` was in the user's command; confirm which gate it bypasses and whether the box was in the state that gate guards.
31. Re-check `media-atlas.service` MemoryMax (1G live vs 6G in tree, `7ee8dfa0c`) — the same pending deploy changes it, so d.1 and that fix would land together.
32. Confirm the provisioner ordering: client row before the hub's first start (a `Requires`/`After` on `pocket-id-config-provision` or the `wait-oidc` gate summit-planner uses).
33. Whether the hub needs a `*-wait-oidc` ExecStartPre (summit-planner has one, 300 s) before its OIDC discovery is required.
34. Whether `pocket-id-secret-rotation` should count `media-atlas` once the file exists (it walks the client-secrets dir — verify it does).
35. Gatus: media-atlas's "login page" check body pattern was proven at `8bba300`; re-prove at `dda43cd` (a page rename would turn the probe into a false 200).
36. Gatus: the 1 s RESPONSE_TIME budget row is still open (`services.md:781`) and a hub refusing to start would flap it harder.
37. The hub's own `identity.db`/`atlas.db` backup row (05:00 dump) assumes the unit runs — a start failure silently ages the dumps.
38. Post-deploy smoke for `map.home.lan` currently asserts `/` 200 + `/api/assets` 401; after OIDC the anonymous page adds a provider button — decide whether the probe asserts it.
39. Verify the passkey slot is claimed before enabling OIDC (row 1355) or the two login paths are both open.
40. Decide whether the owner wants Pocket ID login at all right now, or a passkey-only hub until the slot is claimed (§g.2).
41. Write the callback URL into `docs/services/media-atlas.md` before the client row so the IdP row and the hub cannot drift (the three-way name drift the module's comment warns about).
42. Re-read `docs/todo/services.md:1359` (post-deploy verification row) and merge the new checks into it instead of minting a fourth row.
43. `docs/todo/services.md:1362` (WARN "hub slot unclaimed") becomes more valuable once OIDC exists — OIDC login provisions the account, so the warning's premise changes.
44. Check whether any consumer still reads `/var/lib/media-atlas/hub-api-key` before the owner deletes it.
45. Trash the leftover `result` symlink if this session's evals created one (they used `nix eval`, so none — verify with `git status`).
46. Keep the report's evidence commands short-rev form (done here).
47. If the next deploy is attempted, run `scripts/deploy-when-quiescent.sh --fire` rather than hand-picking a window (the parse error arrived mid-wave).
48. After the deploy, read `media-atlas.service`'s first 60 journal lines for `oidc` — the only honest proof the credential path works.
49. Archive-ritual check: `bash scripts/check-todo-system.sh` and the `status-archive-consistent` flake check after touching the status corpus.
50. Re-run `scripts/session-start-probe.sh` at the next session start — this session never ran it (it started from a paste, not from a plan).

---

## §g QUESTIONS ONLY THE OWNER CAN ANSWER

1. **Who owns the media-atlas OIDC wiring right now?** A parallel session wrote `oidcProviderKey` and the `auth.oidc` block at 23:42 and is presumably mid-task. If it is still theirs, I will not touch the module again (collision risk on a file that just produced a fleet-wide eval outage). If it was abandoned, I will close d.1–d.5 in one commit: `LoadCredential` + `services.integration.media-atlas.oidc` client row + `clientConsumers` + the deleted/used `oidcProviderKey` + the assertions.
2. **Fail-open or fail-closed for a half-wired OIDC?** (a) fail-closed, as the tree does now: the flag is rendered and the unit refuses to start until the wiring lands — loud, but a deploy installs a dead hub; (b) fail-open: render `auth.oidc` only when the client secret file exists, hub runs passkey-only with a `config.warnings` line — never bricked, but a silently missing SSO login looks identical to "not configured". Which posture do you want as the house rule?
3. **Do you want the deploy gated on `nix flake check` green?** The tree is lint-red right now (`deadnix`), CI is red for unrelated auth reasons, and my eval-only green was the same false confidence that produced `8271f211d`. Options: block `deploy.sh` on the two cheap Nix lints (`statix`, `deadnix`, seconds), on the full `--no-build` walk (minutes, 20 GB), or on neither (status quo).

---

## §h Evidence (short revs, re-runnable)

```
git show --stat 1676034f8        # the daemon commit that carried the parse error
git log -1 03a127ad5 --stat      # the fix (1 file, 16+/18-)
nix-instantiate --parse modules/nixos/services/media-atlas.nix
nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath
nix eval --raw .#nixosConfigurations.rpi3-dns.config.system.build.toplevel.drvPath
nix build .#checks.x86_64-linux.statix .#checks.x86_64-linux.deadnix --no-link   # deadnix RED
nix eval --json .#nixosConfigurations.evo-x2.config.services.media-atlas.hub.auth  # oidc block rendered
nix eval --json .#nixosConfigurations.evo-x2.config.systemd.services.media-atlas.serviceConfig.LoadCredential  # absent
nix eval --json .#nixosConfigurations.evo-x2.config.systemd.services.media-atlas.serviceConfig.ExecStart     # carries --auth-oidc-client-secret-file ${CREDENTIALS_DIRECTORY}/pocket-id-secret
pgrep -af 'atlas serve'          # live atlas-36dadcb, NO --auth-oidc-* flags
gh run view 47711342302 --repo LarsArtmann/SystemNix --log-failed   # fails fetching Code-To-CV-Agent
```

Upstream (lock `00476i240`, media-atlas tip `dda43cd`): `internal/identity/oidc.go` — `:15 ProviderKey = "pocket-id"`, `:192` rejects an empty secret-file flag, `:222 readSecretFile` runs at construction (not lazily, despite `newLazyProvider` for discovery).

---

## §i Self-review

**Forgot (until the second pass):** that "eval green" is not this repo's gate; that the `deadnix`/`statix` legs had been skipped by the hook I had just read about; that a rendered `CREDENTIALS_DIRECTORY` reference without a credential is a start-time failure, not a login-time one; that the live unit has _no_ OIDC flags (I assumed the flip had already happened until I read `pgrep -af`); that row 1354 existed with a now-false premise.

**Could have done better:** run `statix`/`deadnix` in the same batch as the parse check (40 s, and the session would have ended with "tree green, hub bricked" instead of "parse fixed, claim wrong"); state in the first reply that the fix was verified only by eval; ask who owns the module before amending around their commit.

**Could still improve:** close d.1–d.5 (pending §g.1); add the two audits (e.2, e.3) so the class cannot recur; make `deploy.sh` refuse a toplevel whose units reference an unmounted credential; and stop claiming a shared tree is "green" while the auto-commit daemon is folding other sessions' half-finished work into HEAD around me.
