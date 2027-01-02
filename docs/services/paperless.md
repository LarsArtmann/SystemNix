# Paperless-ngx Runbook (SSO-only)

`paperless.home.lan` · port 2892 (`lib/ports.nix`) · module `modules/nixos/services/paperless.nix` · vHost in `caddy.nix` (plain `reverse_proxy` — Layer 1, see below)

**State since 2026-09-02: SSO-ONLY login via Pocket ID.** User decision: "I do not like password logins." Regular (username/password) login is disabled while the OIDC bridge is healthy and AUTOMATICALLY restored as break-glass when it degrades.

**Physical intake:** the Brother ADS-1800W scanner feeds this instance via the consume dir — runbook [scanner.md](./scanner.md) (incl. the scanimage-PNM mime trap).

---

## Architecture

| Piece           | What / Where                                                                                                                                                                                                                                                                         |
| --------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| App             | nixpkgs `services.paperless` 3.x, PostgreSQL backend (peer-auth, shared with Immich), `dataDir = /mnt/pool/services/paperless`                                                                                                                                                       |
| Identity        | Pocket ID (`auth.home.lan`), client id `paperless`, PKCE S256 both sides, callback `https://paperless.home.lan/accounts/oidc/pocket-id/login/callback/` (allauth-fixed path) — registered in `pocket-id.nix` `oidcClients` default                                                   |
| Secret bridge   | `paperless-oidc-setup.service` oneshot: reads the Pocket ID client secret via `LoadCredential`, writes the allauth provider JSON (single-line via `jq -c`) + `PAPERLESS_DISABLE_REGULAR_LOGIN=true` + `PAPERLESS_REDIRECT_LOGIN_TO_SSO=true` into `/var/lib/paperless-oidc/oidc.env` |
| Env attach      | `EnvironmentFile = ["-/var/lib/paperless-oidc/oidc.env"]` — attached DIRECTLY via systemd, **never** via the nixpkgs `environmentFile` option (bash `source` strips JSON quotes — the reason the bridge exists)                                                                      |
| Caddy           | plain `reverse_proxy` (native OIDC ⇒ `protectedVHost` would double-auth). `/admin/*` AND exact `/admin` → 403                                                                                                                                                                        |
| Sidecars        | Tika (:9998) + Gotenberg (:3199) for Office/E-Mail consume; native AI behind llama-chat + llama-rag embeddings                                                                                                                                                                       |
| Deploy ordering | deploy.sh restarts `paperless-oidc-setup` BEFORE `paperless-web` (env file read at process start only)                                                                                                                                                                               |

## SSO-only semantics (the non-obvious parts)

- `PAPERLESS_REDIRECT_LOGIN_TO_SSO` is a **client-side JS auto-submit**, NOT a 302. The login page answers **HTTP 200** and auto-submits the first provider form. Anything asserting a redirect status is wrong (the Gatus check asserts the body instead).
- `PAPERLESS_DISABLE_REGULAR_LOGIN` hides the password form on the WEB login. It does **NOT** cover:
  - the Django admin (`/admin/…`) — that is why Caddy hard-blocks it (nobody uses it; `paperless-manage` covers admin operations)
  - the REST API: existing API tokens keep working; username/password auth on the API is a SEPARATE surface (see API caveat below)
- **Logout bounce-back is ACCEPTED** (user decision 2026-09-02): logging out of Paperless while the Pocket ID session is alive auto-bounces you straight back in on the next page load. Single Logout is partial by architecture (see AGENTS SSO section). If this ever needs to change: shorter `SESSION_COOKIE_AGE` / Pocket ID RP-initiated logout — do not "fix" silently.

## Roles → superuser/staff via Pocket ID groups (2026-10-01)

Pocket ID emits a `groups` OIDC claim **only when the client requests the `groups` scope** (`claims_service.go`), which the paperless client now does (appended to the provider `SCOPE`). On each login django-allauth fires `social_account_updated`, and paperless's handler (`signals.py`) maps the claim to Django roles:

| Setting                                         | Value              | Effect                      |
| ----------------------------------------------- | ------------------ | --------------------------- |
| `PAPERLESS_SOCIAL_ACCOUNT_SYNC_GROUPS_CLAIM`    | `groups`           | which claim to read         |
| `PAPERLESS_SOCIAL_ACCOUNT_SYNC_SUPERUSER_GROUP` | `paperless-admins` | membership ⟺ `is_superuser` |
| `PAPERLESS_SOCIAL_ACCOUNT_SYNC_STAFF_GROUP`     | `paperless-admins` | membership ⟺ `is_staff`     |

- **Single source of truth:** `oidcAdminGroup = "paperless-admins"` in `paperless.nix` drives the requested scope, both env mappings, AND the group declaration in Pocket ID (`services.pocket-id-config.provision.userGroups`; provisioner Step 4 creates the group and authoritatively `PUT`s membership). An eval assertion fails if the mapped group is not declared — a rename cannot silently demote every login. <!-- format:allow -->
- **FAIL CLOSED:** the handler sets `is_superuser = <group> in <claim>` on every login, so a missing/empty claim **demotes**. A broken IdP can never leave stale privilege behind. Corollary: a manual `paperless-manage shell -c "...update(is_superuser=True)"` is now **transient** — the next login overwrites it. Grant admin by adding your Pocket ID user to `paperless-admins` (declaratively via `memberUsernames`).
- **First-login gap (known, upstream):** allauth fires `social_account_added` only when _linking_ an account; on auto-signup neither social signal fires, and paperless connects **only** `social_account_updated`. A brand-new user is therefore promoted on their **second** login, not the first. The single SSO user already has an account, so this does not affect them.

## Break-glass (how to get in when Pocket ID is down)

**Automatic:** the SSO flags ride in the SAME env file as the provider JSON. If the Pocket ID secret is missing (provisioner hasn't run / degraded), the bridge writes an empty-providers file WITHOUT the disable flags ⇒ the password login form comes back by itself. SSO fully on or fully off — never a locked-out middle state.

**Manual:** `sudo systemctl restart paperless-oidc-setup.service` (re-runs the bridge), or check the condition gate: `journalctl -u paperless-oidc-setup -n 20`.

**Admin password** lives in sops `platforms/nixos/secrets/paperless.yaml` → `paperless_admin_password` (read by the nixpkgs module via `LoadCredential`).

## Admin-password rotation (the DB-first nuance)

The sops value only **seeds bootstrap** (the nixpkgs scheduler's `superuser-state`). A bare sops rotation is a phantom — the live DB password is unchanged. Correct order:

1. Change the LIVE password in the DB (interactive, on the box — never paste the value into shell history/docs; the Resend-leak class):
   ```bash
   sudo -u paperless paperless-manage changepassword <admin-username>
   # (Django's interactive changepassword prompts for the new value)
   ```
2. Update sops to MATCH: `sudo sops platforms/nixos/secrets/paperless.yaml` (edit `paperless_admin_password`).
3. Deploy (`nix run .#deploy`) and verify the OLD password is rejected on the login form (break-glass path) — expect a login failure, not a lockout (SSO is unaffected).

## Monitoring

| Signal                          | Where                                   | Meaning                                                                                                                                                                                                                                                                                                                                                                                                                   |
| ------------------------------- | --------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Gatus "Paperless"               | `http://localhost:2892/accounts/login/` | `[STATUS]==200` + body has `oidc/pocket-id` + `getElementById` + NO `type="password"` — catches BOTH the bridge degrading (password form back = visible) and the SSO flow breaking                                                                                                                                                                                                                                        |
| Gatus "Pocket ID SQLite Health" | `:9100/metrics`                         | `system_pocket_id_busy_*` — SQLITE_BUSY storm on the auth SPOF (this app's ONLY login path)                                                                                                                                                                                                                                                                                                                               |
| Gatus Tika/Gotenberg            | `:9998/`, `:3199/health`                | consume-path sidecars                                                                                                                                                                                                                                                                                                                                                                                                     |
| Post-deploy smoke               | login body + both sidecars              | functional, not liveness                                                                                                                                                                                                                                                                                                                                                                                                  |
| Post-deploy smoke "mail wiring" | the deployed `paperless-web.service`    | greps `^Environment="?PAPERLESS_EMAIL_HOST=` in the unit file (the nixpkgs module renders the settings as `Environment=` directives and never writes a `paperless.conf`). GREEN since 2026-09-05 (`da439c95`): the red of 2026-09-02 to 09-05 was a phantom, the old smoke read `/var/lib/paperless/paperless.conf`, a file nothing generates. Last read PASS in the battery of 2026-12-27 13:11; nothing open to harvest |

Definitive gatus state (root): `sudo sqlite3 -readonly /var/lib/private/gatus/gatus.db 'select name,status from endpoints;'` — the gatus HTTP API sits behind OIDC and 401s plain curl.

## API auth surface (T13 research COMPLETE 2026-09-03, source+live-verified against 3.0.5 — implementation gated on user go)

**`PAPERLESS_DISABLE_REGULAR_LOGIN` does NOT close the REST API password surface.** Verified in source + live probe (supersedes an earlier claim in this file that it blocked token acquisition — it does not):

- The flag lives ONLY in allauth's login-view path (`paperless/adapter.py pre_authenticate` → the web login form).
- **HTTP Basic on `/api/*` stays open**: DRF's `PaperlessBasicAuthentication` subclasses `BasicAuthentication` → `user.check_password()` directly, no backend chain, no gate. Reachable EXTERNALLY (paperless is Layer-1 plain reverse_proxy — the app IS the auth boundary).
- **`/api/token/` obtain stays open**: `AuthTokenSerializer` calls `django.contrib.auth.authenticate()`; `ModelBackend` (plain password check) runs BEFORE allauth's gated backend, so correct credentials succeed. Live probe with bogus creds returns "Unable to log in", NOT "Regular login is disabled" — the gate is never reached.
- **API tokens keep working regardless** (`TokenAuthentication`): paperless-ai + InboxClean (token provisioned 2026-09-02) are the known consumers; no password-auth consumers exist on this box.

**Recommended closure (not yet implemented — needs user go, Q2 answer was "unsure"):** Caddy-level, zero app change — under `/api/*`, respond 403 when `Authorization` starts with `Basic` (header-prefix matcher), plus an exact block of `/api/token/`. Token consumers (`Authorization: Token …`) pass untouched. Side effect: the official mobile app's password login breaks (it uses `/api/token/`); if the mobile app matters, keep `/api/token/` open and accept Basic being closed only. Ask: "Do you use, or plan to use, the paperless mobile app or any password-based API client?"

## Correspondents are presentation labels, never person identity (2026-11-13)

Paperless correspondents (the `{{ correspondent }}` filename segment and the
classifier's sender prediction) are DOCUMENT presentation: who a paper came
from, spelled the way that paper spells it. They are NOT a contact store and
must never be treated as one — no contact lookup, dedupe, or sync ever keys
on them, and a correspondent name disagreeing with the contacts registry
(Stalwart truth, Kith projection, InboxClean observations) is EXPECTED, not
drift to fix. The contacts registry lives in
`docs/agents/data-ownership.md` ("Contact surfaces"); a person's identity
has exactly one owner and Paperless is not it.

## Classifier / auto-matching semantics (2026-09-06 incident)

The hourly **Train Classifier** task (`PAPERLESS_TRAIN_TASK_CRON`, default
`5 */1 * * *`) trains paperless's ML auto-matching from documents carrying
labels whose matching algorithm is **auto**:

- No auto labels at all → task SUCCEEDS ("No automatic matching items, not
  training") and any stale model file is deleted.
- Auto labels + zero non-inbox documents → fails "No training data available."
- Auto labels + documents whose content is ALL empty → fails with sklearn's
  **"empty vocabulary; perhaps the documents only contain stop words"** —
  the CountVectorizer runs unconditionally before any classifier fit.

Live chain Sep 3–4 2026: an older InboxClean papersync created the `gmail`
tag with matching **auto**, then four password-protected Polish bank
statements arrived with EMPTY content (pdftotext exit 1 "invalid password",
ocrmypdf "encrypted and/or signed, OCR is impossible" → "the content will
be empty") — 22 h of hourly red tasks until an OCR-able JPG provided
vocabulary. Fixes: InboxClean now creates tags with matching **none** and
self-heals legacy auto tags via PATCH on the next sync (correspondents
deliberately keep auto — sender prediction on manual scans is the useful
ML). ML matching is opt-in per label in the UI, never a default.

## Duplicate documents

`PAPERLESS_CONSUMER_DELETE_DUPLICATES=true` (2026-09-06) rejects
byte-identical uploads at the door: the paperless default only WARNED and
stored every copy ("Consuming duplicate … 1 existing document(s) share the
same content", then succeeded with a new document id) — the same statement
mailed to two mailboxes arrived twice within seconds via InboxClean's
per-account ledgers. Repair the four 2026-09-03 documents (two are
duplicates):

```bash
# preview: sudo -u inboxclean … inboxclean paperless --backfill --dry-run
# repair (keeps the OLDEST document per checksum, deletes the rest):
# Everything except the paperless secrets is pulled from the DEPLOYED unit
# file. All five extracted vars are REQUIRED (gate-tested against the live
# CLI 2026-09-12): INBOXCLEAN_CONFIG (the accounts TOML — without it the
# CLI sees only the main account and work-account ledger rows resolve no
# source email, the 2026-08-29 auth-runbook trap), LLM_PROVIDER (the CLI's
# global config gate exits config.api_key_required BEFORE dispatch without
# it — read whatever the deployed unit carries (openai as of 2026-10-15),
# the wrapper script extracts it; this inline block predates that),
# GMAIL_CREDENTIALS_FILE/GMAIL_TOKEN_FILE (the MAIN account's client for
# --decrypt-repair source re-fetch is built from these; the TOML only
# covers extra accounts), DB_PATH, and PATH (carries qpdf).
sudo -u inboxclean env \
  $(grep -oP '(GMAIL_CREDENTIALS_FILE|GMAIL_TOKEN_FILE|INBOXCLEAN_CONFIG|DB_PATH|LLM_PROVIDER)=\S+' /etc/systemd/system/inboxclean-sync.service) \
  PATH="$(grep -oP '^Environment="PATH=\K[^"]+' /etc/systemd/system/inboxclean-sync.service)" \
  PAPERLESS_URL=http://127.0.0.1:2892 \
  PAPERLESS_TOKEN="$(sudo grep -oP 'PAPERLESS_TOKEN=\K\S+' /run/secrets/rendered/inboxclean-paperless-env)" \
  PAPERLESS_DECRYPT_PASSWORD="$(sudo sed -n 's/^PAPERLESS_DECRYPT_PASSWORD=//p' /run/secrets/rendered/inboxclean-paperless-env)" \
  /run/current-system/sw/bin/inboxclean paperless --backfill --prune
```

The sed (not `grep -oP '\S+'`) for the decrypt password preserves embedded
spaces; PAPERLESS_TOKEN is a single token so the cheaper grep is safe.

**Wrapper (2026-10-15):** `scripts/inboxclean-paperless.sh <args…>` automates
exactly this reconstruction (self-elevates, pulls the same vars + PATH from
the unit file and the token/decrypt password from the rendered sops file,
passes all args through to `inboxclean paperless`). Prefer it over the
inline command; the inline form stays as the derivation source if the unit
shape changes (the script fails loud with that pointer when extraction
comes back empty). Live-verified 2026-10-15: `--dry-run` reached the Gmail
listing (surfacing the dead main-account grant, row 472) instead of
`paperless.not_configured`.

## Retro-decrypt repair (existing encrypted statements)

The four 2026-09-03 statements were archived BEFORE the password existed:
their stored bytes ARE the encrypted originals, so re-uploading decrypted
copies cannot dedup against them (different bytes). Repair them in place
with the upstream `--backfill --decrypt-repair` (InboxClean ≥ 2026-09-12 —
needs a flake bump after the upstream push; the deployed c65c797 build does
NOT have it yet):

```bash
# same env reconstruction as above; add --decrypt-repair and preview first:
… inboxclean paperless --backfill --decrypt-repair --dry-run   # preview
… inboxclean paperless --backfill --decrypt-repair             # repair
```

Per encrypted document it re-fetches the source attachment (verified
against the ledger checksum — a mismatched or missing source is skipped
with a reason), decrypts with qpdf, uploads the plaintext with the old
document's metadata, and on a settled consumption task deletes the
encrypted original and repoints the ledger row at the replacement. A
duplicate refusal converges (the pre-existing decrypted copy survives).
Failures are per-document counters; the encrypted original stays in place
and a corrected re-run converges. Requires the corrected env
reconstruction above: INBOXCLEAN_CONFIG for the work-account rows,
GMAIL_CREDENTIALS_FILE/GMAIL_TOKEN_FILE for the main account's source
re-fetch, LLM_PROVIDER for the config gate, and PATH with qpdf.

## Encrypted bank statements

Bank statement PDFs (Polish banks) arrive password-protected. Without the
password paperless archives them with EMPTY content — unsearchable, invisible
to AI — tagged `encrypted` so the gap is visible. With the password set,
InboxClean decrypts them with qpdf BEFORE upload:

```bash
sudo sops platforms/nixos/secrets/inboxclean-decrypt.yaml
# set paperless_decrypt_password to the bank's PDF password, then deploy
```

A PLACEHOLDER value is inert by design (detection + tagging only). The
ledger records the DECRYPTED checksum, so the same statement via the second
mailbox dedups instead of re-uploading.

## Declarative dashboards (saved views)

Paperless v3 dashboards are per-user SAVED VIEWS whose visibility lives in
`UiSettings.settings.saved_views.{dashboard,sidebar}_views_visible_ids`
(migration `0014_savedview_visibility_to_ui_settings`) — env vars cannot
reach them. SystemNix provisions them via the `paperless-dashboard-provision`
oneshot (`services.paperless-dashboard`, enabled in configuration.nix):

- **Mechanism**: mints a DRF token as the paperless OS user
  (`drf_create_token`, peer-auth DB), then drives the REST API. Visibility
  rides the **API v9 legacy fields** (`Accept: application/json; version=9`):
  `SavedViewSerializer.create()` merges them ADDITIVELY into the owner's
  `dashboard_views_visible_ids`. The v10 `ui_settings` POST is a WHOLESALE
  settings replacement (dark mode, language, everything) and is never used
  for writes — only read for the in-provisioner end-to-end assertion.
- **Owner**: `services.paperless-dashboard.owner`, null (default) =
  auto-resolve the single Pocket-ID-linked (allauth SocialAccount) user,
  fallback `admin`. The resolved owner prints in the journal.
- **Create-only**: same-name views are NEVER modified or deleted — manual
  UI edits and widget reordering survive every deploy. Changing a view's
  rules = rename it (or delete it in the UI) and re-run
  `sudo systemctl restart paperless-dashboard-provision.service`.
- **Defaults**: "Gmail Archive" (has-tag `gmail`) and "Encrypted (needs
  attention)" (has-tag `encrypted`). Tag names resolve at runtime; an
  unresolvable tag DROPS that rule with a WARN, and a view with zero
  resolvable rules is skipped entirely (a rule-less view shows ALL
  documents — never provisioned implicitly).
- **appTitle** (optional): PATCHes `/api/config/` with the admin token
  (browser title / login page header).

Adding a view (declarative):

```nix
services.paperless-dashboard.savedViews = [
  {
    name = "Statements";
    icon = "bank";
    filterRules = [ { ruleType = 6; tagName = "encrypted"; } ];
  }
];
```

Icon enum + rule-type ids are validated at eval time
(`documents/models.py` source lists; common rule types: 5 = inbox,
6 = has tag, 17 = not tag, 19 = title/content contains, 43-46 = added /
created from-to). Verify live:

```bash
journalctl -u paperless-dashboard-provision.service -o cat --no-pager | tail -20
# created=N skipped_existing=... dashboard_assertions=N  <- every created
# view was confirmed present in dashboard_views_visible_ids
```

## The Apply AI suggestions workflow (native AI, 2026-12-30)

Paperless's native AI applies its suggestions by itself only through a
workflow that carries the `Apply AI suggestions` action (3.1.0+, #13639);
without one, the suggestions of
`GET /api/documents/<id>/ai_suggestions/` stay manual. The workflow is
declared, not clicked together: `services.paperless-dashboard.workflows`
renders each entry into the body `POST /api/workflows/` takes (the trigger
types and the action type 8 are paperless's integer choices, read at
3.6.2) and the `paperless-dashboard-provision` oneshot creates it,
**create-only by name**: a workflow that exists is left alone, its enabled
switch included, so a disable made in the UI during an incident survives
every deploy (the 2026-10-19 Queue Bills lesson), and a change to a
declared entry lands only after the workflow of that name was removed in
the UI or renamed here.

The route of the suggestions is `services.paperless.llmUpstream`
(`llama-chat` by default: through ai-meter at `/v1/llama-chat` when the
proxy is on, direct at `:8850/v1` otherwise; `fastflowlm` for a host that
runs it). Until 2026-12-30 the endpoint named FastFlowLM's port
unconditionally, dead on evo-x2 since the owner directive of 2026-11-05,
so every native AI call failed at the connection. The proxy key is the
ai-meter client `paperless-ai` (`PAPERLESS_AI_LLM_API_KEY`,
`/run/ai-meter-keys/paperless-ai.env`); the embeddings key stays the
client `paperless`.

**State on evo-x2:** one workflow, "AI suggestions", declared DISABLED.
The provisioner creates it switched off at the first deploy that carries
this, and the go-live is one switch in the UI (the workflows page of the
settings). Disabled on purpose: gate A4 of the AI-max plan (a green
stage-0 eval, the paperless-gpt section below) has not been run against
the llama-chat route, and no live suggestion round was made on 2026-12-30
(the brain was unloaded inside an IO storm, and a session does not wake
it).

The entry holds two actions because paperless keeps `create missing` and
`overwrite existing` per action, and every action is one classification
round of the LLM (plus one localization call: the output language is
German):

- title + tags, create-missing ON, overwrite ON: a document always
  carries a title after consumption (its file name), so the title
  suggestion only lands with overwrite on; the tags it names are created.
- correspondent, create-missing OFF, overwrite OFF: matched against the
  existing correspondents only, never created (a wrongly created one
  would stay in the vocabulary of the classifier).

The trigger is document added (2), the sources at paperless's default
(consume folder, API upload, mail fetch). Paperless skips a document
with empty content by itself.

Reads: the done line of the provisioner carries `ensured_workflows=N
workflow_skipped=N`, and the workflow lives at `/api/workflows/`. Once it
is switched on, each arriving document costs two llama-chat rounds, and
a cold brain makes the first one wait for the load (minutes inside a
storm; `PAPERLESS_AI_LLM_REQUEST_TIMEOUT` is 480 s): the task-queue unit
logs a round that runs out of time.

## Known traps (pointers)

- Engine-switch bootstrap (sqlite→PG `src-version`/`superuser-state` survival) — AGENTS Paperless section
- UI-saved values override env (`app_config.x or settings.X`) — settings-UI writes beat deploys
- v3 filename format needs double-curly; trash dir via tmpfiles
- VM test: `nix build .#checks.x86_64-linux.paperless --no-link --print-out-paths`
- Word, Excel and e-mail files need two sidecars in step: the Tika server must be of the 3.x line (the 4.x server of nixpkgs answers 404 on the route), and under Gotenberg 9 or newer the output type must be `pdf` (it refuses the `pdfa` field) — otherwise every such consume fails — [The Tika pairing](#the-tika-pairing-office-and-e-mail-consume-2027-01-01)

---

## Agent Notes (migrated from AGENTS.md 2026-10-01)

Knowledge below moved verbatim from the root AGENTS.md restructure — it is the authoritative deep context for this service.

### Paperless-ngx (v3 "superb" config)

**Module:** `modules/nixos/services/paperless.nix` — wraps the nixpkgs paperless module (3.1.1 live) at port 2892 (`paperless.home.lan`, Layer 1 plain reverse_proxy), `dataDir = /mnt/pool/services/paperless`. VM test: `tests/test-paperless.nix`. **Runbook: `docs/services/paperless.md`** (SSO-only ops, break-glass semantics, DB-first password rotation, classifier/auto-matching semantics, monitoring map).

- **"Train Classifier" hourly task failures — the empty-vocabulary incident (root-caused 2026-09-06):** paperless's `train_classifier` task only SUCCEEDS trivially when NO auto-matching label exists ("No automatic matching items, not training"). One AUTO tag + zero non-inbox docs → "No training data available."; AUTO tag + non-inbox docs whose content is ALL empty → sklearn `CountVectorizer` raises "empty vocabulary; perhaps the documents only contain stop words" → hourly FAILED tasks (the vectorizer runs unconditionally BEFORE any classifier fit, regardless of labels). Trigger chain live Sep 3-4 2026: InboxClean papersync created the `gmail` tag with matching_algorithm=6 (AUTO) + 4 password-protected Polish bank statements (Wyciąg) archived with EMPTY content (pdftotext exit 1 "invalid password", ocrmypdf "encrypted and/or signed, OCR is impossible" → "content will be empty") → 22 h of red tasks until an OCR-able JPG arrived and provided vocabulary. Fixes: (1) upstream InboxClean creates tags with NONE + self-heals legacy AUTO tags via PATCH (correspondents deliberately KEEP auto — predicting senders on manual scans is the useful ML); (2) statement decryption (see InboxClean section). With no auto labels the task is green — ML matching is opt-in per label in the UI, never a default
- **`PAPERLESS_CONSUMER_DELETE_DUPLICATES=true` (2026-09-06):** paperless's DEFAULT only WARNS on duplicate content and stores it anyway — the same bank statement mailed to two mailboxes arrived via InboxClean's PER-ACCOUNT ledgers within seconds and every byte-identical copy was archived (journal: "Consuming duplicate … 1 existing document(s) share the same content", then succeeded with a NEW document_id). Rejection at the door is correct for an automated archive; papersync's fire-and-forget upload already ledgered the task, so a rejected duplicate never re-uploads. Cleanup of the 2 dupes: `inboxclean paperless --backfill --prune` (keeps oldest per checksum)
- **Layer 1 SSO (native OIDC via Pocket ID, 2026-09-02):** django-allauth `openid_connect` provider; client `paperless` registered in `pocket-id.nix` (callback `/accounts/oidc/pocket-id/login/callback/`, PKCE both sides — allauth URL routing fixes the callback path). `PAPERLESS_SOCIAL_AUTO_SIGNUP=true` provisions the user on first login (first passkey login verified live 2026-09-02). **SSO-ONLY (user decision: "I do not like password logins"):** `PAPERLESS_DISABLE_REGULAR_LOGIN=true` + `PAPERLESS_REDIRECT_LOGIN_TO_SSO=true` ride in the SAME runtime env file as the client secret — a degraded bridge (secret missing → condition-skip → file absent) AUTOMATICALLY restores the password form as break-glass; SSO fully on or fully off, never a locked-out middle. **`REDIRECT_LOGIN_TO_SSO` is a CLIENT-SIDE redirect** — the login template auto-submits the first provider form via JS; there is NO 302. The login page answers 200 with provider form + `getElementById` auto-submit script and NO `type="password"` input — exactly the Gatus + post-deploy smoke signals (a password field reappearing = bridge degraded = break-glass serving). `DISABLE_REGULAR_LOGIN` does NOT cover the Django admin nor API password login: Caddy hard-blocks `/admin/*` (403, live-verified); the REST API keeps password auth for mobile-app compatibility. The provider JSON carries the client secret, so the `paperless-oidc-setup` oneshot (LoadCredential → jq injection) writes `/var/lib/paperless-oidc/pocket-id.env`, attached to all 4 paperless units via `EnvironmentFile = [-...]`. **The env file must NEVER go through the nixpkgs module's `environmentFile` option** — the `paperless-manage` wrapper bash-`source`s that file, and bash strips the inner quotes of raw JSON (`{"a":"b"}` → `{a:b}`, verified) which then fails `json.loads` in Django settings and breaks every manage command incl. the daily exporter; systemd's EnvironmentFile parser takes unquoted values literally, hence direct unit attachment. `server_url` is the BARE issuer (allauth's `wk_server_url` appends `/.well-known/openid-configuration` when the URL lacks `/.well-known/`); `token_auth_method = client_secret_basic` pinned per the paperless v3 migration note. Break-glass without redeploy (root): `rm /var/lib/pocket-id/client-secrets/paperless && systemctl restart paperless-oidc-setup paperless-web` → password form returns; restore via `systemctl restart pocket-id-provision paperless-oidc-setup paperless-web`. <!-- format:allow -->
- **PostgreSQL backend** (`database.createLocally`, shared with Immich, peer-auth unix socket — no password secret). **The engine-switch bootstrap trap (live incident 2026-08-18):** the nixpkgs scheduler preStart gates `manage.py migrate` on `${dataDir}/src-version` and `manage_superuser` on `${dataDir}/superuser-state` — BOTH survive an engine swap and match (same package version/password), so a fresh PG DB gets NO tables and NO admin: scheduler crash-loops `UndefinedTable: relation "auth_user" does not exist` and web/consumer/task-queue fail as dependencies. `paperless-sqlite-to-pg-migration` oneshot (ConditionPathExists on legacy `db.sqlite3`) drops BOTH files so the bootstrap re-runs once; remove `db.sqlite3*` after PG proves stable to self-neutralize it
- **Paperless AI on llama-chat:** `PAPERLESS_AI_LLM_*` → `services.paperless.llmUpstream` (default `llama-chat`: `http://127.0.0.1:8107/v1/llama-chat` through ai-meter, direct `:8850/v1` without it; `fastflowlm` for a host that runs it — until 2026-12-30 the endpoint named FastFlowLM's `:52625/v1` unconditionally, dead on evo-x2 since 2026-11-05). Dummy API key `local-llm-no-auth` in the unit environment (llama-index requires a key; the local servers ignore Authorization), replaced by the minted proxy key of the ai-meter client `paperless-ai` through `/run/ai-meter-keys/paperless-ai.env`. `PAPERLESS_AI_LLM_REQUEST_TIMEOUT = 480` because the brain loads on demand (111-202 s to `/health` for the Qwen4 cold load in the sandbox, far longer inside an IO storm; the value was FastFlowLM's cold-load budget). The native suggestions apply themselves only through the workflow described under "The Apply AI suggestions workflow". **UI-saved values OVERRIDE env vars** (`paperless/config.py`: `app_config.x or settings.X` — DB rows beat env), so env-var changes appear dead if the settings UI ever saved a value. **AI capability audit + adoption roadmap (2026-10-02): `docs/research/2026-10-02_paperless-ngx-ai-deep-dive.html`** — adoption score 42/100; the actionable items are queued in TODO_LIST.md/docs/todo/services.md (workflow automation, paperless-gpt extraction, env hygiene, vision OCR); Azure remote OCR + clusterzx/paperless-ai were evaluated and rejected there (finding #7)
- **Embeddings (RAG semantic search) on llama-server (GPU):** `PAPERLESS_AI_LLM_EMBEDDING_*` → llama-server embeddings instance (`:8848/v1`, model `bge-m3`), dummy API key `llama-server-no-auth`. Served by the `llama-rag` module — two lightweight llama-server instances (embeddings + reranker) on the GPU (ROCm). See the llama-rag section below. **llama-rag config-DISABLED 2026-09-16** (mid-load spin regression, see the llama-rag section) — these env vars now point at a dead endpoint; paperless-ai disables RAG gracefully until the module is re-enabled
- **Outbound email rides the mail relay (2026-09-02):** `PAPERLESS_EMAIL_*` → `127.0.0.1:25` when `services.mail-relay` is enabled (VM tests / relay-less hosts omit the block entirely — Django keeps its inert localhost default). Share links + account mails; see the Mail Relay section. **Inbound mail consumption is UI-configured** (Settings → Mail accounts/rules; poll cron `PAPERLESS_EMAIL_TASK_CRON`, default */10) — needs a mailbox decision, nothing to deploy
- **Every `paperless-manage` invocation runs a deployment WRITE-PROBE into DATA_DIR (2026-09-16):** paperless-ngx 3.1.x `src/paperless/checks.py:33` writes `__paperless_write_test_<pid>__` into DATA_DIR on EVERY manage call — any unit that execs `paperless-manage` under `ProtectSystem=strict` needs `ReadWritePaths = [ cfg.dataDir ]` (+ `unitConfig.RequiresMountsFor`, which also satisfies mount-gating-audit). Symptom when missing: `OSError: [Errno 30] Read-only file system: …__paperless_write_test_…` killing every manage call downstream — the 2026-09-16 `paperless-dashboard-provision` failure (`token mint failed for 'admin'` was pure collateral: the mint rides the same manage wrapper)
- **Tika (9998) + Gotenberg (3199)** via `configureTika` — Office/E-Mail consume path. Ports in `lib/ports.nix` (gotenberg default 3000 collides with forgejo). Resource-tiered (2G MemoryMax, ioTier.background). **Gotenberg 8.36 OTel autoexport trap:** its always-on metrics uploader defaults to `https://localhost:4318` (TLS error against plaintext collector, every 60s) and its autoexport path parses the endpoint as a URL — schemeless `localhost:4318` becomes `https:///v1/metrics` ("no Host"). Unlike code-configured Go otlp*http, it REQUIRES the scheme: `OTEL_EXPORTER_OTLP_ENDPOINT=http://localhost:4318`
- **PG-level dump (2026-09-21):** `paperless-db-backup.timer` (nightly 02:00 + jitter, Persistent) runs `pg_dump --format=custom` as postgres (peer auth) onto `/mnt/pool/backups/paperless` (14d retention; pool leaf via the mount-gated `paperless-db-backup-dir` oneshot, deploy.sh provisioner-restarted); backup-coordination watches the dump via the separate `paperless-db` registry entry (the document-exporter manifest check stays independent). miniflux-backup pattern; this is the paperless DR path once the postgres hot-db wave moves the cluster off `@` snapshot coverage.
- **v3 features wired:** `PAPERLESS_TRASH_DIR = ${dataDir}/trash` (30d; tmpfiles rule creates it), barcode splitting (`ENABLE_BARCODES` + `ENABLE_ASN_BARCODE`, PATCHT + Code-39 ASN), `CONSUMER_RECURSIVE`, filename format `{{ created_year }}/{{ correspondent }}/{{ title }}` — v3 REQUIRES double-curly (single-curly still auto-converts via `convert_format_str_to_template_format` but warns on every start; the VM test caught this)
- **Monitoring:** Gatus login-page body check (`pat(*Paperless-ngx sign in*)` + `pat(*oidc/pocket-id*)` SSO button when Pocket ID is enabled — functional, not just 200) + Tika `:9998/` + Gotenberg `:3199/health`, all Discord-alerting; 6 services in system-health `monitoredServices`; deploy smoke in `post-deploy-check.sh` (login body + SSO button + both sidecars). **The mail-wiring smoke was a permanent phantom-RED until 2026-09-05:** it grepped `/var/lib/paperless/paperless.conf`, a file NOTHING generates — the nixpkgs module renders `services.paperless.settings` as `Environment=` directives in the deployed unit (verified live), and `/var/lib/paperless` is the legacy pre-pool dataDir anyway. The check now greps `/etc/systemd/system/paperless-web.service` (symlink to the store unit) and has been PASSING continuously since the 2026-09-05 fix — current status: mail wiring verified, no action pending. Rule: probe the surface the config actually lands on — verify the delivery mechanism before writing a file-path assertion
- **Old SQLite data:** pre-PG export sits in `/mnt/pool/services/paperless/export`; recover via `document_importer` if wanted (user decision pending). Old traps still true: flakes only see TRACKED files (`git add` new modules at write time); hardened oneshots get scratch space from `mktemp -d`, never host paths under `ReadWritePaths` (status 226)

## AI enrichment bridge: paperless-gpt (2026-10-02, AI-max plan A8)

`services.paperless-gpt` (module `paperless-gpt.nix`, loopback :8106, NO vHost —
the embedded UI has no auth) adds what native paperless AI cannot do: custom-field
extraction (Append/Update/Replace write modes) and tag-gated background
processing (`paperless-gpt-auto` → `paperless-gpt-auto-complete`; retry cap 3 →
`paperless-gpt-failed`). Package: `pkgs/paperless-gpt.nix` from the tag-pinned
`paperless-gpt-src` input (v0.31.0, MIT; version mirrors the input ref). Token:
runtime-minted (`paperless-gpt-token` oneshot, bank-sync pattern — zero sops).
LLM: llama-chat (qwen3.6-35b, always-on 32k window) via the OpenAI-compatible
path — the `llmUpstream` default since 2026-11; traffic routes through
ai-meter when that proxy is enabled. Suggestion language pinned German.
Safe defaults: `CREATE_NEW_TAGS=false` (existing vocabulary only) +
`PRESERVE_EXISTING_METADATA=true`. Vision OCR options exist but stay OFF
(`ocrProvider = "off"`) — and the route is DEAD, not just uneval'd: the openai
vision provider shares OPENAI_BASE_URL with the main LLM (llama-vlm NOT
reachable as a vision backend), and ollama was removed 2026-10-12 (never
re-add); setting `ocrProvider = "llm"` throws at eval until a llama-vlm
bridge or an upstream base-URL split lands.

**Build trap — the swc carrier (2026-11-19):** pinned @swc/core 1.16.13
ships its Linux addon as a read-only zstd "SWCNZSTD" carrier whose load-time
security check fails under Nix with NO env-knob escape
(SWC_NATIVE_BINDING_CACHE(_SKIP_SECURITY_CHECK) only exists ≥ 1.16.17), so
`pkgs/paperless-gpt.nix`'s preBuild zstd-decodes every `swc.*.node` to the
raw addon in-build (nixpkgs' bookorbit pattern — decode is hash-invisible to
`npmDepsHash`). Consequence for bumps: the Go-side `vendorHash` (PAGZjn…)
was only ever exercised AFTER the npm stage first went green — on an npm-tree
change, expect one fresh FOD round (`got:` hash) before the build passes.

**Stage-0 eval (A3):** `sudo scripts/paperless-ai-stage0-eval.sh` renders the
per-field suggestion-quality table for 10 representative docs via
`GET /api/documents/<id>/ai_suggestions/` (read-only — computes, never applies).
Includes the reasoning-burn check (empty suggestions = the qwen3.6-moe
think-token signature). Run it before enabling the Apply-AI-suggestions
workflow (A4 gate).

**Quarterly re-audit (A24):** re-run the adoption audit
(`docs/research/2026-10-02_paperless-ngx-ai-deep-dive.html` baseline, score
42/100) every quarter — next due 2027-01-02. Check: native AI version delta
(new suggestion targets?), paperless-gpt release notes (upstream is ACTIVE),
flm consumer count vs the connection budget in `docs/services/fastflowlm.md`.
Since 2026-10-27 this cadence ALSO owns the decision-triage eval loop
(decision-triage plan §5/T8 — ONE cadence, not two): regenerate the bench
corpus (`scripts/paperless-decision-bench.sh --corpus`), re-run `--score`
(now with the top-2 margin gate simulation), and fold owner corrections of
triage-written tags into the corpus as golden labels. P2 shadow data (when
the pack answers) supersedes the label-noisy corpus as the accuracy number.

## Decision-triage gate: paperless-triage (2026-10-27, plan P1)

`services.paperless-triage` (module `paperless-triage.nix`, NO listener —
timer oneshot every 5 min) sits IN FRONT of the paperless-gpt pipeline: a
document only receives the `paperless-gpt-auto` tag after a LOCAL yes/no
verdict clears a probability-margin threshold. The gate exists to make the
2026-10-19 burn class impossible (70 receipts terminal-failed because
gpt's retry cap outruns any LLM outage — trap 1 above).

- **Verdict provider = llama-chat (:8850, via ai-meter `llama-chat`
  upstream — owner single-endpoint direction 2026-10-27), NOT FastFlowLM**:
  the deployed flm v1.0.2 has no logprobs support (binary-proven 2026-10-27;
  upstream added it later), and llama-server 0.6.0 carries `top_logprobs`
  (live-proven: Faktura sample → margin +0.985, letter → −0.985). Margin =
  renormalized p(YES)−p(NO) over the first content token's top_logprobs —
  raw confidence saturates near 1.0 on right AND wrong answers (bench §d;
  the T2 margin scoring confirmed Jev's top-2 margin saturates on the
  doc_class task too). Threshold 0.6 initial, calibrated from shadow data.
- **Routing:** margin ≥ threshold → add `paperless-gpt-auto` (extraction
  pipeline runs); below → add `needs-review` (saved view "Needs Review
  (triage)"); `encrypted`-tagged docs skip (nothing extractable); empty
  OCR content → needs-review without an LLM call. Writes are ALWAYS
  additive `bulk_edit modify_tags` — never `PATCH` (trap 3) — and never
  touch `document_type` (trap 2).
- **Failure posture (trap 1, inverted):** verdict endpoint down → the
  sweep writes NOTHING, increments
  `paperless_triage_refusals_total{reason="verdict_down"}`, and exits 0
  (repeated nonzero exits would walk the 5-min timer into startLimitBurst
  and silently brick the unit; the metric + Gatus absence-check alert
  instead). Docs stay untagged and queued — no terminal states, ever.
- **Watermark semantics:** candidates = `added__gt` since the last sweep
  (first run looks back 15 min ONLY — the ~800-doc `new` backlog is
  deliberately not mass-triaged; backfill is owner-gated). The watermark
  holds at the OLDEST undecided doc so parse-failures retry; terminally
  decided docs are MRU-skipped. Max 5 verdicts per sweep (blast-radius
  cap), 4000 content chars, 180 s per-call timeout, 20 min unit timeout.
- **Monitoring:** textfile `paperless_triage.prom` (decisions/refusals/
  backlog/margin/latency/tokens/psi_skip), Gatus unit-state check +
  verdict-down absence-check, backup-coordination freshness on
  `/var/lib/paperless-triage/last-sweep` (1 h tolerance), system-health
  monitored unit. IO-PSI admission via `maintenance-entry-gate` (soft
  skip — storm-skips surface as freshness staleness, not unit failures).
- **Token:** runtime-minted (`paperless-triage-token` oneshot,
  paperless-gpt-token pattern — zero sops); ai-meter client key
  runtime-minted when the proxy is on. P2 (cloud shadow) + P3 (custom
  fields) stay gated on the plan §6 owner pack.

**VM test:** `tests/test-paperless-triage.nix` (mock llama-chat with the
logprobs shape; proves Faktura→PASS, letter→review, entity provisioning,
metrics, and sweep idempotence end-to-end). Bench calibration:
`scripts/paperless-decision-bench.sh --score` now prints the per-doc
top-2 MARGIN column + a margin≥0.6 gate simulation alongside the
confidence≥0.9 one.

**Paperless 3.3.1 API contract traps (VM-proven 2026-10-29, cost 4 test
iterations):**

1. `POST /api/documents/bulk_edit/` with `method=modify_tags` requires
   BOTH `parameters.add_tags` AND `parameters.remove_tags` to be PRESENT
   (an `[]` is fine); omitting either returns
   `400 {"non_field_errors":["remove_tags not specified"]}`. The sweep
   always sends `remove_tags: []` — the call is strictly additive.
2. `GET /api/tags/?name=<x>` is NOT a server-side filter on 3.3.1: the
   declared lookups are `name__istartswith/iendswith/icontains/iexact`
   (filters.py `CHAR_KWARGS`), so an unmatched `name=` param is silently
   IGNORED and the response contains ALL tags — `results[0].id` is then
   whatever tag has the lowest pk, not the tag you asked for. All
   name→id resolution (sweep `tag_id_of`, provisioner existence checks,
   test lookups) must exact-match client-side over
   `?page_size=100000` results. The T6 provisioner's original
   `.count > 0` check had exactly this bug: once ANY tag existed the
   heal would create NOTHING (drift stays).
3. Failure reasons from paperless calls must ride the WARN line
   (`curl --fail-with-body` output captured and appended) — the four
   iterations the `remove_tags` 400 stayed invisible behind a bare
   "bulk_edit failed" are the standing proof.

## Accounting field extraction on scanned invoices (2026-10-19 go-live)

> **DRIFT RESOLVED 2026-10-27 (decision-triage plan T6):** the missing
> entities are now DECLARED and re-provisioned idempotently —
> `paperless-gpt.nix` declares the gpt lifecycle tags + `faktura` via
> `services.paperless-dashboard.ensureTags` and `Invoice number`/`Issue
> date` via `ensureCustomFields` (create-only, converges on every deploy —
> a restore can no longer keep them missing). Root cause (live-probe
> reconstruction): every entity CREATED on 2026-10-19 (faktura tag,
> `Invoice number` 1000012, `Issue date` 1000013, and `paperless-gpt-auto`
> 1000010 — created manually at pilot go-live) vanished while ALL
> pre-pilot entities (gpt's startup tags 1000005-7, the six pilot fields,
> the whole document set incl. post-restore docs) survived — consistent
> with the SUPERB-restore window clobbering exactly the pilot-evening DB
> state; the exact restore mechanics are not reconstructible from the live
> DB alone. The nightly `paperless-db-backup` (since 2026-09-21) is the
> real DR path for the next one. Verify post-deploy:
> `journalctl -u paperless-dashboard-provision | grep ensured`.

The owner's accounting pilot (manually tagged `Accounting` + `faktura` docs,
fields `Brutto in PLN`/`VAT in PLN` monetary, `VAT percentages`/`NIP`/
`Payment status` select) is now extracted automatically by paperless-gpt:

- **Fields added via API (create-only):** `Invoice number` (string, id
  1000012) + `Issue date` (date, id 1000013). Selected for extraction:
  Brutto in PLN (1000006), VAT in PLN (1000003), Invoice number, Issue date —
  `settings.json` `custom_fields_enable=true`, `custom_fields_write_mode=
  "append"`. Monetary values carry the currency prefix (`PLN86.84`), matching
  both the extraction prompt contract and the owner's manual pilot values.
- **Select-type fields are DELIBERATELY excluded** from LLM extraction
  (NIP/VAT percentages/Payment status): paperless stores select values as
  option IDs (opaque tokens), an LLM answer can't match them, and paperless-gpt
  has no label→id mapping — those stay manual/workflow-assigned.
- **Pipeline:** tag `paperless-gpt-auto` (id 1000010) → gpt background poll
  → suggestions → Append-mode apply → `paperless-gpt-auto-complete`;
  failures → `paperless-gpt-failed` (terminal).

**Live traps (2026-10-19, all hit and recovered):**

1. **The retry cap is faster than any LLM outage.** The auto poll runs every
   ~10 s and `AUTO_TAG_MAX_RETRIES=3` counts poll cycles (in-memory tracker,
   resets only on daemon restart) — ~30–60 s of flm unavailability
   terminal-fails EVERY queued document. NEVER leave auto-tagged docs queued
   while flm is down: remove the auto tag first, re-tag when the LLM serves.
   Recovery: remove `paperless-gpt-failed`, re-add `paperless-gpt-auto` with
   the FULL tag set, restart gpt if the tracker is saturated.
2. **Consumption workflows in 3.3.1 can match UNTYPED documents.** The
   "Queue Bills for AI field extraction" workflow (id 1000003,
   `filter_has_any_document_types=[Bill]`, type=CONSUMPTION) auto-tagged
   SEVEN untyped scans (`document_type=null`) within minutes of its creation —
   gpt's `modification_history.db` records `[new paperless-gpt-auto]` as the
   tag set it saw at pickup. Master `matching.py` would reject (the
   `allowed_document_type_ids` guard excludes `None`); 3.3.1 evidently
   evaluates differently. The workflow is DISABLED; re-enable only after a
   one-scan re-test, or tag-gate it (`has_tags: Accounting`) instead of the
   doctype filter. Evidence: docs/todo/services.md row "workflow matching
   anomaly". **Second occurrence 2026-10-19 evening:** the scanner session
   re-enabled it believing the filter had been rebuilt (its wrap report item
   32) — the live filter was unchanged and it burned 70 campaign receipts
   overnight (210 gpt attempts, 0 successes). Re-disabled 2026-10-20 02:45;
   all 70 cleaned via `POST /api/documents/bulk_edit/` with
   `{"method":"modify_tags","parameters":{"remove_tags":[<tagId>]}}` (the
   legacy `remove_tag`+`parameter` shape 400s "tag not specified" on 3.3.1).
   Recovery of burned docs = remove `paperless-gpt-failed`, then when flm
   serves: `systemctl start fastflowlm.socket`, wait for a 200 chat completion
   through ai-meter `:8107/v1/fastflowlm` (cold load 2-5 min), THEN re-add
   `paperless-gpt-auto` to the docs (full tag sets) — extraction lands within
   ~10 s per doc via the background poll.
3. **`PATCH /api/documents/<id>/` REPLACES the whole tag set** (DRF
   semantics): always send the complete desired tag list or you wipe tags.
   This wiped the pilot docs' Accounting/faktura tags during the incident;
   restored from gpt's modification history + tag-listing evidence.
4. **Everything rides flm** — guard-capped restores (3/day) plus an IO-storm
   afternoon leaves extraction dark exactly like the native AI. The
   memory-emergency-guard runbook owns that lifecycle; do NOT race a trip
   zone with the 21.6 GB cold load.

Statement fields (IBAN/amount/period, A9 scope) remain future work: the
bank-sync statement uploads are already metadata-complete at upload time.

## llama-vlm live verification (A15, 2026-10-02)

First verified inferences since system-796: :8128 (Qwen3-VL-8B captioner) —
correct image description in 100s/image, cold load 5m07s, 8.9 GB RSS.
:8127 (Gemma-4-E4B) — text-only works (35s for a 5-token answer), but the
VISION path exceeds 10 MINUTES per 32x32 image (mmproj processing as
configured; n_slots=4 CPU split suspected) — do NOT wire it into any vision
pipeline without a slot/parallelism retune; the captioner is the vision
workhorse. Both sockets survived sustained load without wedge (24 min soak).

Both statements date from the CPU build. The captioner was removed on
2026-12-13 ([visionreviewd.md](./visionreviewd.md)), and on the iGPU build
with `--parallel 1` the e4b vision path answers in 14.4 s
([llama-rag.md](./llama-rag.md)).

## The Tika pairing: Office and e-mail consume (2027-01-01)

Paperless does not read Office and e-mail files itself: the consumer hands each
one to the Tika server on this host (`services.tika`, loopback, the port of
`ports.tika`) and keeps what Tika returns. The client that makes those calls is
`tika-client` 1.0.0, part of the pinned paperless-ngx: it reads a file with
`POST /tika/form/text` and `POST /meta/form`, and a buffer with `PUT /tika/text`.

**What was wrong.** nixpkgs' Tika is 4.3.0, and Tika 4 no longer has the
multipart routes: `/tika/form/text` answered 404 from the day that version
reached this host (2026-12-31). Every Word, Excel and e-mail consume failed
its task from then on (`consume_file` in `journalctl -u paperless-consumer`),
the task named no document, and the unit read `active` throughout: the
post-deploy battery asked only whether Tika was running. The 18 Office files of
the Drive export of 2026-12-30 were archived as text renderings for that
reason.

**The pairing.** `services.tika.package` is `pkgs/tika-server-standard.nix`:
the runnable jar of Tika 3.3.1 from the Apache archive (its published SHA-512
was compared before the hash was written down), wrapped the way nixpkgs wraps
its own build (the same JRE modules and `--add-opens` flags, `tesseract` on the
PATH while OCR is on). 3.3.1 is the release paperless-ngx's own compose files
pair it with (`docker/compose/docker-compose.ci-test.yml` at v3.6.2). Three
things keep the pairing honest:

1. an assertion of the module fails every evaluation of a host whose Tika is
   not of the 3.x line, naming both versions;
2. `nix build .#checks.x86_64-linux.paperless-tika-routes` starts the paired
   server inside the build and reads a marker word out of a Word file, an
   Excel file and a buffer through the three routes (shown red on Tika 4.3.0
   on exactly the two text routes, green on 3.3.1);
3. the post-deploy battery reads the route on the server the generation runs
   ("Tika reads a file through `/tika/form/text`").

**For the person at the browser.** Until the generation that carries both
halves (the route and the rendition below) is live, a Word, Excel or e-mail
file dropped into the consume folder is not archived: its task fails and the
file leaves the consume folder. Keep the original elsewhere until the document
shows in the archive, or upload a PDF. From that generation on such files are
consumed again.

**Lift the pin** the day nixpkgs' paperless-ngx pairs with a Tika that serves
its client's routes again (or its client stopped calling the multipart routes):
set `services.tika.package` back to the default, delete
`pkgs/tika-server-standard.nix` and the assertion, and build the check first;
it says whether the new pairing holds.

**The read that tells the two apart** is one call, and it prints 200 on a
paired server and 404 on Tika 4:

```bash
curl -s -o /dev/null -w '%{http_code}' -X POST -F file=@/etc/hostname http://127.0.0.1:9998/tika/form/text
```

**The second half: the rendition (Gotenberg 9, 2027-01-02).** With the route
answered, the next 18 Office uploads of the same export failed again, at the
other call. After Tika, paperless-ngx asks Gotenberg for the archive rendition
of every Office and e-mail file (`parsers/tika.py`, `_convert_to_pdf`; the mail
parser's merge route), and it sends the form field `pdfa` whenever the output
type is a pdfa one, which is its default (`PAPERLESS_OCR_OUTPUT_TYPE=pdfa`).
nixpkgs' Gotenberg is 9.16.0 since the same lock wave, and Gotenberg 9 refuses
that field with HTTP 400 (its answer names the field and its new name,
`nativePdfA`). paperless-ngx 3.6.x does not support Gotenberg 9
(paperless-ngx#14839, closed as not a bug), so the module asks for plain PDF:
`PAPERLESS_OCR_OUTPUT_TYPE = "pdf"`. The original stays the archive's source
of truth; only the rendition changes, from PDF/A-2b to a plain PDF.

Four things hold it:

1. an assertion of the module fails every evaluation of a host whose Gotenberg
   is 9 or newer while the output type is a pdfa one;
2. the post-deploy battery reads the task queue's environment (the output type
   is `pdf`);
3. the battery then starts paperless-ngx's own client through the package's
   launcher and converts a small Word file through the running Gotenberg with
   the fields that output type implies (shown red under `pdfa` with
   Gotenberg's own answer, green under `pdf`);
4. the setting is a fallback: a value stored in the application configuration
   of the instance (the web UI's settings, API `/api/config/`, field
   `output_type`) overrides it, and the instance stored none on 2027-01-02. A
   `pdfa` chosen there brings the failure back while every leg but the third
   stays green.

**Lift the second pin** the day paperless-ngx ships a client for Gotenberg 9
(its release notes would say so): drop the setting and the assertion together.

---

## Incoming: Google Drive bulk import (2026-10-19, dormant)

The `services.drive-paperless` module (runbook: [google-sync.md → Drive → Paperless/Immich ingest](./google-sync.md)) will feed Drive-sourced documents into this instance hourly once the google-sync OAuth go-live completes: PDFs + office/text/email/e-book formats with correspondent = account (Google Drive (private) / Google Workspace), tags = `google-drive` + per-account, title = filename stem, created = Drive modified time. Byte-identical duplicates are rejected server-side (sha256). Expect a LONG consumption tail after the first big batch: OCR + AI classification process serially in the task queue — watch the paperless_tasks collector (failed tasks alert fires if the load breaks something). Raster images NEVER land here: they route to Immich when `ingestImages` is enabled (default off; see the google-sync runbook's Immich sub-checklist).

## A Drive export into the archive: `archive-corpus-tree` (2026-12-31)

`scripts/archive-corpus-tree.sh` (`nix run .#archive-corpus-tree -- …`) reconciles
a folder tree of exported documents with this instance, so that tree and archive
agree afterwards: every document of the tree is in Paperless once, carrying its
path in the custom field `source_path`, and every receipt that a bank-sync
transaction names carries that transaction's reference in `bank_sync_receipt`
(the field bank-sync reads back, [bank-sync.md](./bank-sync.md)). The first run
took the owner's Drive export of 2026-12-30. The script prints one line per
file and three summary lines (`# files=…`, `# skip: …`, `# links: …`,
`# ledger: …`); a dry run (`--dry-run`) writes nothing anywhere.

**Order of a run.** Stage the export on the pool first (`/mnt/pool/backups/…`;
the root disk has no room, and `~/.cache` is outside every backup): expand
nested archives beside the main folder, keep the manifest of the staging step
(listing, transaction dumps, metadata) OUTSIDE the folder given as `--root` —
a manifest inside it is corpus and gets archived. Then:

1. `--dry-run` over the whole tree. Read the counts against the plan: uploads
   equal the documents that are new, `exists` the ones already archived, and
   the skip classes what the triage said (compare the script's `source_path`
   lines with the triage table by script, never by eye).
2. One real document: the script directly, with `--limit 1` and without
   `--link` and `--statement-ledger` (a ledger row whose file is not archived
   yet is a failed item). Read the document back through the API: title,
   `created`, correspondent, tags, `custom_fields`.
3. The whole upload as a transient system unit (it takes minutes per dozen
   documents; a tool call is cut at the end of its turn):
   `sudo systemd-run --unit=<name> --collect -E PATH=/run/current-system/sw/bin:/usr/bin:/bin …`
   — a system unit finds no `bash` and no `env` without that PATH, and the
   script's shebang is `#!/usr/bin/env bash`.
4. `--link` (receipts to transactions), then `--statement-ledger … --db …`
   (the statements in bank-sync's own table), then `--tag-existing` for the
   documents that were archived before this run.
5. `--verify <plan file>` with the saved output of the upload passes, at the
   end and again whenever the archive is doubted: a read-back that makes GET
   requests only. Every document the plan names (`UPLOAD`, `EXISTS` and
   `DUPLICATE` lines; dry-run lines with `doc=-` name none) is read and
   printed as `VERIFY-OK`, `VERIFY-DIFF <reason>` or `VERIFY-UNREADABLE`, then
   `# verify: planned=… ok=… differs=… unreadable=… notes=…`; the exit is 2
   on a difference or an unreadable document. A reason is a planned tag the
   document lacks, a missing or differing `source_path`, or, for an upload,
   another `created` day; a differing day on a document that existed before
   the run is a `VERIFY-NOTE`, because the run never re-dates it.

**What a file becomes.** Checksums decide: a file whose sha256 is in the state
file (`--state`) or in the instance is never uploaded again. A file is skipped
as `secret` (key stores, credential exports), `bank-data` (transaction and
statement exports), `media`, `web-source` (saved pages and source code: print
them to PDF in the staging step), `container`, `junk` (`.DS_Store`, `__MACOSX`),
`asset` (images under a folder named logo, logos, assets, public photos, video
originals, document fonts, or under a folder named with `--asset-dirs`; and an
image that names itself a logo, banner, icon, cover or profile picture), or
`skipped` when its metadata row says `kind` `skip`. Everything else is a
document: PDF, office, text, CSV, images.

**Metadata** (`--metadata`, a TSV with the columns `path sha256 kind doc_date
issuer recipient amount currency invoice_no title notes entity source_tag`)
is the operator's word for a file: title, date (noon local time), issuer as
correspondent, entity as a tag, amount and invoice number for the link pass.
Paths are relative to `--root`. An empty `entity` column means no entity tag;
only a file without a row takes the first folder of its path as its entity.
Rows without a date take the file's modification date. Values the owner
extracts by hand into that table (amounts, dates, invoice numbers) are session
scratch and are not committed.

**The link pass** reads bank-sync's transactions (`--tx`, a TSV export) and
gives a receipt its transaction by reference number (whole words inside a
transaction's text), by the transfer id an export names in the file name, or
by amount and date (same currency, same cents, date inside a window); rows
that are a fee, a conversion, a direct debit or a bank-detail check are no
purchase and are left out of the matching, because their text names the
transfer they belong to and made that transfer's receipt ambiguous. Two
different candidates with nothing that names one leave the receipt
`bank-sync-unmatched` (`--unmatched-out` lists them with the reason; a real
run without it writes the list under
`${XDG_STATE_HOME:-~/.local/state}/archive-corpus-tree/unmatched-<UTC
stamp>.tsv` and names the file in a `# unmatched-out:` summary line).

**Facts of this instance that the script depends on.** A `string` custom field
holds 128 characters and a path of a corpus is longer: `source_path` is created
as `longtext` (the type of an existing field can be changed with one PATCH on
`/api/custom_fields/<id>/`, and a value set before the change is then read as
empty and is set again). Paperless rejects a whole upload on one too-long
value (HTTP 400), so a failing upload names its field in the error line.
Correspondents and tags are created on demand (`--create-correspondents`);
titles are cut to 128 characters.

**Office documents and saved mails (read 2027-01-01).** The Office consume
path of this instance is broken: `tika.service` runs Tika 4.3.0, which
answers 200 on `PUT /tika` and `PUT /tika/text` and 404 on
`/tika/form/text`, the route the consume task of paperless 3.6.2 calls
(tika-client 1.0.0; `paperless-task-queue` journal: `Client error '404 Not
Found' for url 'http://127.0.0.1:9998/tika/form/text'`), so a `.docx` or
`.xlsx` is uploaded and then fails its task. A `.txt` that starts with mail
headers is read as a mail and stops at "Missing 'from'". Until the route is
repaired ([docs/todo/services.md](../todo/services.md)) the staging step
renders Office documents as plain text (paragraphs and table cells; one line
per sheet row) and copies a saved mail with one first line added, marks the
originals `kind` `skip`, and archives the text files; a drawing-only document
(no `w:t` in its body) has no text to render and stays unarchived.

**Journal.** A document that evidences a journal entry is linked with
`journal documents link --entry <id> --document <id>` in `~/books`
([journal.md](./journal.md)); the opening balance sheets of the two companies
and the invoices behind the accrual entries of December 2025 are linked
(2026-12-31). The link is the whole relation: the entry keeps its bank-sync
source, the document keeps its receipts.

**The run of 2027-01-01** (the Drive export of the `business` folder,
staged on the pool with its nested archive expanded): 827 files planned, 644
documents (550 distinct; a byte-identical file is one document with every
path in its `source_path`), 159 uploaded, 432 patched by `--tag-existing`
and 212 already converged, 11 receipts linked (5 by reference number, 6 by
amount and date), 91 receipts left `bank-sync-unmatched` (65 without a
candidate transaction, 26 without an amount), 5 statement rows in bank-sync's
`paperless_uploads`; 183 files skipped (87 assets, 30 media, 21 web pages, 20
by a `skip` row, 15 bank exports, 5 secrets, 2 containers, 2 other, 1 junk).
Three passes were needed (a deploy of another session stopped Paperless
under the second; the third resumed by checksum). Evidence:
[report](../status/2027-01-01_06-25_drive-business-export-reconciled-into-paperless-159-uploads-11-receipt-links-5-ledger-rows-journal-evidence-linked-office-consume-path-found-broken-full-status-a-to-g-self-review.md).
