# Mail Relay — Central Outbound SMTP (Postfix Null Client)

**Module:** `modules/nixos/services/mail-relay.nix` (`services.mail-relay`, enabled in `platforms/nixos/system/configuration.nix`)
**Deployed:** 2026-09-02 — ships with a PLACEHOLDER credential; go-live is a 10-minute operator task (below).

---

## What it is

One Postfix null client on `127.0.0.1:25` (loopback-only, unauthenticated, **no local
delivery**) that relays every outbound mail through ONE authenticated upstream
submission endpoint:

```
paperless / forgejo / cron+system mail
        │  plain SMTP (no auth, no TLS — loopback only)
        ▼
postfix null client (127.0.0.1:25, mydestination="")
        │  AUTH + mandatory TLS (smtp_tls_security_level=encrypt)
        ▼
smtp.resend.com:587  (credential: sops mail_relay_password)
```

Why a shared relay instead of per-app SMTP credentials: one sops secret to rotate,
provider rejections visible in one `mailq`, local queue + retry when the provider
hiccups, and apps never hold the upstream credential. Why not direct-to-MX:
residential egress has no rDNS — every provider rejects it.

## Consumers

| Consumer         | Wiring                                                                                                                                                                                                                                                       | What it gains                                          |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------ |
| Paperless-ngx    | `PAPERLESS_EMAIL_*` → 127.0.0.1:25 (paperless.nix, relay-gated)                                                                                                                                                                                              | Share links, password-protected archives, account mail |
| Forgejo          | `[mailer]` plain SMTP → 127.0.0.1:25 (forgejo.nix, relay-gated)                                                                                                                                                                                              | Issue/PR notifications                                 |
| Immich           | `services.immich.settings.notifications.smtp` → 127.0.0.1:25 (immich.nix, relay-gated; username/password unset = nodemailer sends unauthenticated)                                                                                                           | Album invites/updates, test mail                       |
| System/cron mail | `recipient_canonical_maps` rewrites root@/postmaster@ recipients → `systemMailRecipient` (default `fromAddress`); `smtp_generic_maps` rewrites senders. aliases(5) is INERT on a null client (local(8) never runs) — the canonical map is the real mechanism | cron failure output reaches the inbox                  |

**Pocket ID is deliberately NOT on the relay** — its go-kit emailer fails CLOSED
(`tls=auto` = mandatory STARTTLS) and the TLS mode lives in its DB, not env. It
keeps direct Resend implicit-TLS `:465` and needs its own NEW API key (the old
one was revoked 2026-08-18; one new key can be pasted into both sops files).

**Immich notifications are DECLARATIVE since 2026-11-15** (`services.immich.settings.notifications.smtp`
in immich.nix, relay-gated like forgejo): 127.0.0.1:25, no auth, from `immich@larsartmann.cloud`
(the Resend-verified nix-email domain; generic maps don't touch it — they only rewrite
`@home.lan`/`@evo-x2` forms). Correction of the pre-2026-11-15 claim below-history: with
`IMMICH_CONFIG_FILE` in use the settings FILE **replaces** the DB config entirely — admin-UI
config saves throw "Cannot update configuration while IMMICH_CONFIG_FILE is in use" and UI-era
DB values are ignored; nothing "lives in Immich's DB". Any future admin surface Immich wants
must be declared in the Nix settings block (defaults fill the rest).

## Go-live (operator, ~10 min)

1. **Resend account** (or any provider with an SMTP submission endpoint):
   create an API key (`re_...`). Resend's SMTP username is the literal string
   `resend`; the API key is the password. Leave the key's domain restriction on
   "All domains" (or scope it to `larsartmann.cloud`) — a key scoped to another
   domain gets `550 ... not authorized to send emails from larsartmann.cloud`.
2. **Verify `larsartmann.cloud` in Resend** (_Domains → Add domain_ → add the
   shown SPF + DKIM DNS records → wait for "Verified"). Until then sends from
   `noreply@larsartmann.cloud` are REJECTED with
   `550 This API key is not authorized to send emails from larsartmann.cloud` —
   the message BOUNCES and the queue drains instantly (live 2026-09-06), so
   `mailq` stays empty and the "Mail Relay Queue" check stays green; the
   `status=bounced` line in the postfix journal is the real signal.
   **Status 2026-09-18:** steps 1+3 are DONE (real key deployed,
   `mail_relay_credential_placeholder 0`) and the runbook test send is ACCEPTED
   (`status=sent (250 ...)`, live 2026-09-18). SPF CORRECTION 2026-09-21
   (live dig + domains repo): the SPF records are DONE — the apex lockdown
   `v=spf1 -all` DELIBERATELY STAYS (non-sending-domain hardening; Resend
   never sends with an apex envelope-from), and Resend's SPF verification
   rides the LIVE routing-subdomain CNAMEs `send.larsartmann.cloud` →
   `send.forge.rmta.net` + `rsend.larsartmann.cloud` →
   `rsend-euw1.forge.rmta.net` (domains repo `318affa`; NEVER add
   `include:amazonses.com` to the apex). The 250 may still be the
   owner-address allowance (`lars@larsartmann.cloud`): confirm "Verified" in
   the dashboard, then confirm a paperless share-link / forgejo notification
   reaches a non-owner inbox.
3. **Set the credential** (interactive editor, never on a command line — the
   fish_history leak class):
   ```
   SOPS_AGE_KEY=$(sudo cat /etc/ssh/ssh_host_ed25519_key | ssh-to-age -private-key) \
     sops platforms/nixos/secrets/mail-relay.yaml   # replace the PLACEHOLDER value (as your user)
   sudo systemctl restart postfix
   ```
   The sops template restartUnits also restarts postfix on the NEXT deploy; the
   manual restart makes it immediate.
4. **From address already set**: the module default IS
   `noreply@larsartmann.cloud`; nothing to change in `configuration.nix`.
   Override `services.mail-relay.fromAddress` / `systemMailRecipient` only if
   system mail (root@, cron output) should land somewhere other than the
   from address's mailbox.
5. **End-to-end test** (`sendmail` IS on the system PATH as the postfix
   setgid wrapper, live-verified 2026-09-06):
   ```
   printf 'Subject: relay test\n\nok\n' | sudo sendmail -f noreply@larsartmann.cloud you@example.com
   journalctl -u postfix -n 50   # status=sent (2xx from upstream)
   ```
   Paperless: _Settings → Share links_ → create a link with "Email" → check inbox.
   Forgejo: trigger a test notification (close an issue you're subscribed to).

## Paperless INBOUND mail (separate feature, UI-configured)

Mail consumption (poll a mailbox, consume attachments as documents) is configured
entirely in the Paperless UI (_Settings → Mail accounts_ + _Mail rules_) — no env
vars, stored in its PostgreSQL. The polling task runs every 10 min by default
(`PAPERLESS_EMAIL_TASK_CRON` overrides the cron). Needs an IMAP mailbox decision
(app password for Gmail) — nothing to deploy, see paperless docs.

## Troubleshooting

- **`550 This API key is not authorized to send emails from larsartmann.cloud`
  (`status=bounced`, queue drains instantly)**: the credential AUTHENTICATED —
  the from-domain lacks authorization. Either `larsartmann.cloud` is not yet
  Verified in Resend (go-live step 2) or the API key is domain-scoped to a
  different domain (recreate with "All domains" / `larsartmann.cloud`).
- **No bounce notifications ever arrive**: by design — Resend rejects
  null-sender DSNs (`MAIL FROM <>` → `550 Invalid from field`, live
  2026-09-06), so postfix's NDRs are discarded. No loop, but failed sends are
  visible ONLY in `journalctl -u postfix`. Since 2026-12-26 (in tree, live
  from the next deploy) the verdicts collector counts those rejected NDRs
  under `node_mail_relay_ndr_rejected_total` and no longer as bounces.
- **Everything defers (`mailq` non-empty, `status=deferred`)**: credential still
  the PLACEHOLDER, or provider rejects the from-domain. Upstream 4xx/5xx lines
  land in `journalctl -u postfix`.
- **`Authentication failed`**: key rotated at the provider but sops not updated →
  sops-edit `platforms/nixos/secrets/mail-relay.yaml` with the SOPS_AGE_KEY one-liner
  (go-live step 3), restart postfix.
- **Config changed but postfix didn't pick it up**: shouldn't happen — the module
  stamps settings into a `postfix-config-stamp` restartTrigger (the nixpkgs
  module has none of its own). Secret changes ride the sops template
  `restartUnits`.
- **Monitoring**: Gatus "Mail Relay (SMTP)" (TCP :25), "Mail Relay Service"
  (postfix failed/start-limit states from system-health), and "Mail Relay
  Queue" (the `mail-relay-metrics` collector: queue depth vs
  `queueAlertThreshold`, credential PLACEHOLDER flag — fail-closed), and
  "Mail Relay Canary" (the weekly canary's staleness gauge, the bullet below).
  A red TCP
  check with postfix active = listen socket wedged (restart postfix). A firing
  queue check AFTER go-live is one of two things. Genuine upstream rejections
  (provider outage, expired key, unverified sender): read `mailq` +
  `journalctl -u postfix`. Or the `node_exporter` scrape outran its budget in
  an I/O storm while the relay was healthy (2026-12-13 10:06 CET: fired with
  `queue=0` on every collector run; `journalctl -u mail-relay-metrics` prints
  `queue=` per run and node_exporter logs `broken pipe` per aborted scrape).
  Since 2026-12-14 the check pins `client.timeout = "15s"` (the unset gatus
  5.38.0 default measured at 10 s; live since generation 1055, Gatus restarted
  2026-12-15 01:59), so only a scrape slower than that fails it.
  The collector itself failing (`mv ... Operation not permitted`) is the
  textfile foreign-owner class — fixed 2026-09-06 (mktemp + AmbientCapabilities
  CAP_FOWNER, self-healing; regression-tested), guarded by
  `scripts/audit-textfile-tmp.sh` (pre-commit + CI). Do NOT reintroduce a
  fixed `.tmp` name or a hardcoded `/run/secrets-rendered` path — real sops
  renders under `/run/secrets/rendered`, and the SASL path must stay
  interpolated from the sops template definition.
- **Transport verdicts (2026-11-12, residue-plan R5)**: the SEPARATE
  `services.mail-relay-verdicts` collector (root, journal access, writes
  `mail-relay-verdicts.prom` — do NOT confuse with this service's own
  postfix-user `mail-relay-metrics` unit writing `mail-relay.prom`; one
  owner per file) folds relay-hop `postfix/smtp` journal verdicts into
  `node_mail_relay_{sent,bounced,deferred}_total`, rejection classes, and
  the rolling rejection window (its held-queue leg was removed 2026-11-16:
  queue depth is `mail-relay-metrics`' concern). Born from the 2026-11-11 Resend outage: every
  outbound application mail bounced `550 domain not verified` for hours
  while the pipeline recorded success at the client 250 hop (3 recruiter
  pairs burned). Pages via SigNoz "Outbound Mail Bounced at Relay"
  (`increase(node_mail_relay_bounced_total[10m]) >= 1`). Triage:
  resend.com → Domains → artmann.tech re-verify, then
  `journalctl -u postfix` relay-hop lines, then `cv misroute --reason
  non-delivery` for ledger pairs the bounce burned. Fixture selftest:
  `scripts/test-mail-relay-verdicts-collector.sh` +
  `mail-relay-verdicts-selftest` flake check.
- **A null-sender relay line is not a bounce (2026-12-26, in tree, live from
  the next deploy)**: postfix answers every relay bounce with a non-delivery
  notification sent `from=<>`, the relay rejects that too, and its relay-hop
  line looked like any other bounce. So `node_mail_relay_bounced_total`
  counted every real bounce twice, and the NDR's class 3 (invalid-from)
  overwrote the bounce's real class in the same run. The collector now reads
  the qmgr lines of a run that saw a bounce (`<queue id>: from=<>,`), one
  journal walk from a quarter of an hour before the window because a run
  boundary can fall between a bounce and its NDR, and counts a null-sender
  rejection under `node_mail_relay_ndr_rejected_total`. The bounce counter
  therefore counts real mail only from that deploy on: its rate halves
  against the series before it.
- **Triage record 2026-12-26 (the bounce-only series since 2026-11-22)**:
  every `status=bounced` line the journal holds since 2026-12-20 is one real
  mail and its NDR. The real one is from `applications@artmann.tech` (the CV
  pipeline's public sender) to a recruiter address and reads `550 The
  artmann.tech domain is not verified`; two seconds later `postfix/bounce`
  names the NDR's queue id, qmgr enters it `from=<>`, and the relay rejects
  it `550 Invalid from field` at MAIL FROM. Five real bounces in that window
  (2026-12-24 05:01 to 2026-12-25 18:23), four of them job applications; the
  counter rose by 2 for each (2186 to 2196), so the +40 over the 14 days
  before 2026-12-22 were 20 real bounces, which is why every daily delta was
  even. The class gauge read 3 after each of the five and never 1 (SigNoz,
  ten points). The rule "Outbound Mail Bounced at Relay" fired on the
  2026-12-24 05:01 bounce (`alert.count` 1 at its 05:05 and 05:10
  evaluations in SigNoz's own journal; `state: inactive` an hour later is
  the fired-and-resolved state); evaluations before 2026-12-21 are outside
  the journal retention, so their firing is inferred from the unchanged rule
  and not read, and a Discord delivery is not logged there at all. Decision:
  sending is broken for every sender on artmann.tech and the rejections are
  not wanted. The domain still carries Resend's records (DKIM
  `resend._domainkey`, the `send` and `rsend` CNAMEs, read 2026-12-26), so
  the missing verification sits on Resend's side: resend.com → Domains →
  artmann.tech → Verify (the owner's step), then `cv misroute --reason
  non-delivery` for the applications the bounces burned.
- **Weekly canary (2026-12-26; live on evo-x2 since generation 1091, switched
  2026-12-26 16:27):**
  `mail-relay-canary.timer` sends one mail a week through the relay
  (`services.mail-relay.canary`; on evo-x2 as the CV pipeline's sender
  `applications@artmann.tech`, the relay's only organic sender today, to the
  system alias). Why: the bounce rule pages only when something is sent, and
  a relay nobody sends through stays silent while broken (the relay accepted
  no send between 2026-11-22 and 2026-12-26; only the organic sends paged).
  `mail-relay-canary.service` submits over SMTP on loopback like every other
  client, finds its queue id by its Message-ID in the relay's journal and
  reads the relay's own verdict line: `status=sent` exits 0 and writes
  `last-accepted`; a bounce, a deferral, no queue id (the relay refused the
  submission) or no verdict within 90 s exits 1 (a failure toast through
  `onFailure`; a bounce pages through the bounce rule too). State in
  `/var/lib/mail-relay-canary/` (`last-run`, `last-accepted`, `last-verdict`,
  `last-detail`). The 5-min `mail-relay-metrics` collector turns it into
  `mail_relay_canary_last_run_epoch`, `mail_relay_canary_last_accepted_epoch`
  and `mail_relay_canary_stale` (1 once a canary ran and none was accepted
  within `maxAgeSeconds`, 8 days), behind the Gatus check "Mail Relay Canary".
  A fresh deploy is not red until its first run, and the timer is `weekly`
  with `Persistent = true` (Monday 00:00 plus up to 30 min): read the
  verdict after each run (`journalctl -u mail-relay-canary`, then
  `cat /var/lib/mail-relay-canary/last-verdict /var/lib/mail-relay-canary/last-detail`).
  The first run, 2026-12-28 00:17:39, read `bounced`:
  `550 The artmann.tech domain is not verified`, the unit exit 1,
  `mail_relay_canary_stale 1`, the check red (the alert relay forwarded its
  `triggered` state at 00:35:46). That is the pipeline's failure seen through
  the canary, and every weekly run ends so until the domain is verified at
  Resend (the owner's step in the bullet above); the canary itself is
  proven by that run (submit, queue id, the relay's verdict line). Any
  verdict other than that bounce and `sent` (`deferred`, `no-queue-id`,
  `no-verdict`, `submit-failed`, `journal-unreadable`) is a defect of the
  canary. The Gatus API answers 401 without a token from an agent shell:
  read the check through the alert relay (`journalctl -u gatus-alert-relay`
  then grep `Mail Relay Canary`) or on its dashboard. A canary
  that arrives is one mail a week titled `mail relay canary <id>`; nothing to
  do with it. Fixture selftest: `scripts/test-mail-relay-canary.sh` +
  `mail-relay-canary-selftest` flake check.

**Verification**: `tests/test-mail-relay.nix` (VM: loopback-only listener, null-client
config, sender+recipient rewrite E2E, collector fail-closed) and
`scripts/post-deploy-check.sh` §12 (live: postfix active, SMTP banner, placeholder
WARN, paperless.conf wiring, collector textfile).

---

## Agent Notes (migrated from AGENTS.md 2026-10-01)

Knowledge below moved verbatim from the root AGENTS.md restructure — it is the authoritative deep context for this service.

### Mail Relay (central outbound SMTP, 2026-09-02)

**Module:** `modules/nixos/services/mail-relay.nix` (`services.mail-relay`) — Postfix NULL CLIENT on `127.0.0.1:25` (`lib/ports.nix` `mail-relay`): loopback-only, unauthenticated, NO local delivery (`mydestination=""`), everything relayed through ONE authenticated upstream submission endpoint (default Resend `smtp.resend.com:587`, `smtp_tls_security_level=encrypt`). Runbook + go-live: `docs/services/mail-relay.md`.

- **Consumers:** Paperless (`PAPERLESS_EMAIL_*` → 127.0.0.1:25, relay-gated — Django's `EMAIL_ENABLED` flips on precisely because the host is no longer the literal string `localhost`; paperless 3.1.0 `settings.py`), Forgejo (`[mailer]` PROTOCOL "" plain SMTP, relay-gated), and system/cron mail (`recipient_canonical_maps` rewrites root@/postmaster@ → `systemMailRecipient`; `smtp_generic_maps` texthash rewrites locally-generated senders — generic maps hit envelope AND headers). **aliases(5) is INERT on a null client** — aliases only apply in local(8) delivery and `mydestination=""` means local(8) NEVER runs, so the nixpkgs `rootAlias` option is decorative here; the recipient canonical map (applied at cleanup, BEFORE queuing) is the real mechanism.
- **`texthash:` NOT `hash:`** — `postfix-setup` only postmaps `services.postfix.mapFiles` when its OWN unit changes, so a sops-rotated credential would never reach a `.db` map; texthash reads the rendered file live. The smtp client daemon runs as `mail_owner` (postfix) and is NOT chrooted (nixpkgs master.cf renders `-`), hence the sops template `mail-relay-sasl` is postfix:postfix 0400. Raw secret stays root-owned (only the template is read).
- **Collector outage 2026-09-02..06 (845+ failed runs, Gatus "Mail Relay Queue" red 4 days — postfix itself NEVER failed):** commit `64d68d7d` switched `mail-relay-metrics` from root to `User = postfix` (fixing a real showq-EACCES) but the LAST root-era run left a root-owned `mail-relay.prom` behind; in the sticky 1777 textfile dir the postfix user cannot rename over a foreign-owned file without CAP_FOWNER, so EVERY run died at `mv` and the textfile froze. Compounding it, the collector probed a HAND-WRITTEN `/run/secrets-rendered/mail-relay-sasl` path that does not exist (real sops-nix renders under `/run/secrets/rendered/` — check the deployed postfix main.cf, not the fixture) and flagged the credential missing on every run. **The VM test VALIDATED the bug:** `mock-sops.nix`'s template-path DEFAULT was itself `/run/secrets-rendered/` — fixture and bug agreed, prod disagreed (same class as the `email_states` fixture trap). Fixes: SASL path INTERPOLATED from `config.sops.templates."mail-relay-sasl".path` (single source of truth with postfix's texthash map — never a literal), unique `mktemp` tmp + `chmod 644` + `trap rm EXIT` + `CapabilityBoundingSet = "CAP_FOWNER"` on the unit (self-heals the stale root-owned file — NO manual rm needed), mock-sops default corrected to `/run/secrets/rendered/`, and a VM-test regression step that seeds a root-owned prom + asserts the collector recovers and the journal never says "missing or unreadable". **Class-wide:** ALL textfile collectors (attic, backup-coordination, buildcache, gpu-active, psi/nvme/amdgpu, system-health, pool-recovery, signoz clickhouse-xfs, signoz-coverage, pocket-id secret-rotation, snapshots pool-metrics) were converted to the same mktemp+CAP_FOWNER pattern; `scripts/audit-textfile-tmp.sh` (pre-commit + CI) rejects fixed-tmp writes and `/run/secrets-rendered` literals — negative-tested. memory-emergency-guard/sev1-escalation are ALLOWLISTED: both already carry CAP_FOWNER + CAP_DAC_OVERRIDE, so the caps defeat the sticky-dir rule and conversion is cosmetic there — revisit on touch.
- **The nixpkgs postfix module has NO restartTriggers** — a config change re-links main.cf via postfix-setup but the RUNNING master keeps the old config. The module stamps settings into a store-path `postfix-config-stamp` trigger; sops rotation restarts postfix via the template's `restartUnits`.
- **Go-live state (2026-09-06, live E2E-verified):** the REAL Resend key is deployed (`mail_relay_credential_placeholder 0`) and the full chain works mechanically: local inject → queue → TLS+AUTH to `smtp.resend.com:587` ACCEPTED → Resend rejects at DATA with `550 This API key is not authorized to send emails from larsartmann.cloud` — auth PASSES, the FROM DOMAIN is not authorized (domain unverified in Resend, or the key is domain-scoped elsewhere — Resend keys can carry a domain restriction; create one with "All domains" or scoped to `larsartmann.cloud`). **Monitoring consequence:** a 550 BOUNCES and drains the queue instantly, so the "Mail Relay Queue" check is GREEN again and no longer signals the pending go-live — the journal `status=bounced` line is the pending signal now. **Resend rejects null-sender DSNs** (the auto-bounce riding `MAIL FROM <>` got `550 Invalid from field`, live 2026-09-06) → NDRs are silently discarded (no double-bounce loop, queue self-drains, but senders never learn of failures). Remaining user step: verify `larsartmann.cloud` in Resend (Domains → SPF/DKIM records) — then re-run the runbook test send. **UPDATE 2026-09-18 (E2E re-test): Resend now ACCEPTS** (`status=sent (250 ...)`, `dsn=2.0.0`, queue drains clean) — the 550 era is over; likely Resend's account-owner-address allowance (`lars@larsartmann.cloud` IS the owner). SPF CORRECTION (2026-09-21, live dig + domains-repo evidence): the earlier "replace the apex SPF" instruction was WRONG — the SPF records are DONE. The domains repo onboarded Resend 2026-09-06 (`318affa`) with SPF-ROUTING SUBDOMAINS, not apex SPF: `send.larsartmann.cloud` → `send.forge.rmta.net` and `rsend.larsartmann.cloud` → `rsend-euw1.forge.rmta.net` (both LIVE, both carry valid SPF — the euw1 target answers `v=spf1 include:amazonses.com ~all`), alongside DKIM `resend._domainkey` and strict `_dmarc p=reject; adkim=s` (satisfied by DKIM exact alignment, `d=larsartmann.cloud`). The apex `v=spf1 -all` is DELIBERATE non-sending-domain hardening (Resend's envelope-from never uses the apex) and MUST NOT be replaced — replacing it would WEAKEN the domain (SPF pass for apex-aligned mail from any SES sender). Remaining user steps: confirm "Verified" in the Resend dashboard, then the non-owner delivery probe (paperless share link / forgejo notification).
- **Pocket ID stays direct-Resend :465 (implicit TLS), NOT on the relay** — routing it through the plaintext relay would fail (pocket-id validates `smtpTls` and the plaintext relay offers no TLS). It needs its own NEW Resend key (old one revoked 2026-08-18; the replacement sits in sops `pocket-id.yaml` `pocket_id_smtp_password`, re-pasted 2026-09-06 via `467983e8`).
- **Pocket ID SMTP root cause + fix (2026-09-17, "Failed to send test email / SMTP host is not configured")**: Pocket ID 2.x moved the application configuration into a DB-backed actor — the `SMTP_HOST`/`SMTP_PORT`/`SMTP_USER`/`SMTP_FROM` env vars the nixpkgs module renders are read ONLY when `UI_CONFIG_DISABLED=true` (source-verified v2.14.0 `appconfig/service.go` `loadDbConfigFromEnv`; the actor bootstraps from the `config_migrated` kv row or defaults, never env). Our DB actor state had empty SMTP values, so every send failed `failed to configure emailer: SMTP host is not configured` while the env vars sat uselessly in the unit. Fix: the module sets `UI_CONFIG_DISABLED = true` + `SMTP_TLS` (new `smtp.tls` option, enum `none|starttls|tls`, default `tls` = implicit TLS for :465; the model default `none` would plaintext-handshake :465 and die) and configuration.nix overrides `smtp.from = "noreply@larsartmann.cloud"` (the module default `noreply@home.lan` can NEVER deliver — Resend rejects unverified domains; Resend's allowance for sending to the ACCOUNT OWNER's own address may still make the test email work before domain verification). The nixpkgs wrapper exports `SMTP_PASSWORD` from the sops credential at start (`systemd-creds cat`), so the key never touches the sqlite DB or its backups. CONSEQUENCES: (1) the admin UI Application Configuration page is now read-only — ALL app config (passkeys, email toggles, CIMD, LDAP) is env/schema-default owned; (2) UI-era DB overrides are inert; (3) the env path validates the WHOLE config at startup (`validateEnvConfig`), so a bad SMTP env value = IdP boot failure = fleet-wide SSO outage — check `journalctl -u pocket-id` right after any smtp.* change. Remaining go-live step: verify `larsartmann.cloud` in Resend (Domains → SPF/DKIM) for delivery beyond the account owner's own address; deploy + re-click "Send test email" (admin user `lars@larsartmann.cloud`).
- **Immich SMTP is admin-UI-ONLY** (zero nixpkgs module options — verified): notifications live in Immich's DB (Administration → Settings → Notifications → 127.0.0.1:25, no auth). Survives deploys.
- **Monitoring:** Gatus "Mail Relay (SMTP)" (raw TCP check, `[CONNECTED]`) + "Mail Relay Service" (`system_service_state_failed`/`start_limit_hit` for postfix) + "Mail Relay Queue" (`mail-relay-metrics` textfile collector: queue depth vs `queueAlertThreshold` 5, credential PLACEHOLDER flag — fail-closed, kills the "sends defer silently" phantom-green) + `postfix` in system-health `monitoredServices` default list (missing-unit-tolerant, monitor365 precedent). **Verified by:** `tests/test-mail-relay.nix` (VM: loopback-only :25, null-client config, sender+recipient rewrite E2E via `postqueue -j` JSON, collector fail-closed — the offline relayHost `127.0.0.2:1` makes delivery REFUSE deterministically, so the message defers instead of bouncing on internet-connected build hosts) + `post-deploy-check.sh` §12 (live: postfix active, SMTP banner via `/dev/tcp`, credential verdict derived from the collector textfile — the rendered SASL map is 0400 postfix under the 0700 root sops dir, so a direct read from the user-run smoke is a permanent false "SASL map missing" WARN even with a real key deployed, live 2026-09-06 — `paperless-web.service` wiring grep, collector textfile).
