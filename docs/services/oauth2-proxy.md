# oauth2-proxy (Layer 2 forward-auth bridge)

**Service:** `services.oauth2-proxy-config` — `modules/nixos/services/oauth2-proxy.nix` (wrapper over nixpkgs `services.oauth2-proxy`). Port 4180 (`lib/ports.nix`), loopback only — never has its own vHost; Caddy `protectedVHost`s call it via `forward_auth localhost:4180`. The `auth.<domain>` vHost routes `/oauth2/*` here (login/callback legs). <!-- format:allow -->

One instance fronts every Layer 2 vHost: each registry entry with `vHost.layer = "protected"` (SigNoz, SearXNG, PapDashboard, Crush Daily, ai-meter, llama-chat, indexer-web, tq, the dashboards, …; the generated Service Matrix in `integration-registry.md` is the list) plus the hand-written `tasks`, `seo` and `problems` vHosts. No app that signs in with Pocket ID itself sits behind it any more — immich and reports-system were the last two (moved off in tree 2026-12-10, live with the next deploy; the registry asserts the pairing away). It is down ⇒ external access to all of them breaks (LAN bypass unaffected — `protectedVHost` keeps LAN traffic off this path entirely). Layer semantics: [docs/agents/sso-dns.md](../agents/sso-dns.md).

## What it serves

| Route              | Auth | What                                                                     |
| ------------------ | ---- | ------------------------------------------------------------------------ |
| `/oauth2/auth`     | none | The forward-auth decision endpoint Caddy calls on every external request |
| `/oauth2/sign_in`  | none | Login redirect target (Caddy 401-handler sends users here)               |
| `/oauth2/callback` | none | OIDC code callback (redirectURL `https://auth.<domain>/oauth2/callback`) |
| `/oauth2/sign_out` | none | Logout — clears the shared `.<domain>` cookie for ALL Layer 2 apps       |
| `/ping`            | none | Liveness (ExecStartPost gate)                                            |

## Ops

- **Provider wiring** — oidc, issuer `https://auth.<domain>`, clientID `oauth2-proxy` (the one client in the provisioner's DEFAULT list; everything else registers via its own module). Scope `openid profile email`; **PKCE S256** (`code-challenge-method`). Client secret comes from the provisioner path (`/var/lib/pocket-id/client-secrets/oauth2-proxy`) when provision is enabled, else sops `oauth2_proxy_client_secret`.
- **`whitelist-domain` is load-bearing** — `[".<domain>"]` + `.<cloudDomain>` when set. Without it the OIDC callback succeeds but the post-login redirect back to the original vHost 500s (`domain / port not in whitelist`). Any new top-level domain serving protected vHosts must land here.
- **Cookie secret format is unit-gated** — `oauth2_proxy_cookie_secret` (sops) must base64-decode to EXACTLY 16/24/32 bytes; a `+`-privileged ExecStartPre fails the unit at start with the byte count if not. Rotate: `openssl rand -base64 32` → sops → restart (invalidates all Layer 2 sessions).
- **The client secret credential is checked at start (2026-12-24)** — an unprivileged `ExecStartPre` (`oauth2-proxy-client-secret-guard`, in the unit's sandbox, after the cookie-secret check and before the OIDC gate) refuses to start the unit when `$CREDENTIALS_DIRECTORY/client-secret` is missing, empty or ends in a whitespace byte. oauth2-proxy sends the credential's bytes as they are and Pocket ID hashes exactly those, so one trailing line feed turned every token exchange into `invalid_client` and the sign-in of every protected vHost into the error page, for every client outside the LAN. The refusal names the byte, the symptom and the fix; the pass line in the journal gives the byte count alone, never the secret. Fix a refused start through [pocket-id.md](./pocket-id.md) (the provisioner trims its files at its start), then restart this unit.
- **Who is \"external\"** — the gate's matcher is `not remote_ip 127.0.0.1/8 192.168.1.0/24`: every address outside the LAN gets forward-auth, a phone on the owner's NetBird mesh included, because a peer reaches evo-x2 with its `100.112.x.x` address over the mesh route of the LAN. That is the gate as designed: one Pocket ID sign-in, and the cookie then lasts for its lifetime. Whether mesh peers should count as LAN is an owner decision (the row in [docs/todo/services.md](../todo/services.md)).
- **Provision restart chain** — `partOf pocket-id-provision.service`: the client secret loads via systemd `LoadCredential` at process start, so a provisioner secret regeneration must bounce this unit (the partOf does it). Same reason a manual secret rotation needs `systemctl restart oauth2-proxy`.
- **Boot ordering** — `mkOidcGate` (DNS → TLS → discovery-endpoint curl, 300s budget; dnsblockd needs ~2min at boot) with `TimeoutStartSec = 6min` (> the gate budget). StartLimit deliberately 10/300s (boot races).
- **`SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt`** — the NixOS-merged bundle including the dnsblockd-CA. Without it Go's TLS silently misses the custom CA and token exchanges against `auth.<domain>` fail 500.
- **Symptoms** — post-login redirect 500 ⇒ whitelist-domain; token-exchange 500 ⇒ SSL_CERT_FILE; `invalid_client` at exchange ⇒ secret desync (see [pocket-id.md](./pocket-id.md) recovery), or before 2026-12-24 a client secret file that ended in a line feed (the start check above refuses that since); a native-OIDC app behind this gate ⇒ a registry pairing the eval refuses since 2026-12-10 (`oidcBehindForwardAuth`): move the entry to `vHost.layer = "plain"` ([docs/agents/forward-auth.md](../agents/forward-auth.md)).
- **`setXauthrequest` + `X-Auth-Request-User/Email`** — `protectedVHost` copies these headers to backends; apps wanting the identity read them, they are NOT trusted on LAN-bypass paths (set only after forward-auth).

## Related

- [pocket-id.md](./pocket-id.md) — the IdP side; client provisioning + secret desync recovery
- [docs/agents/sso-dns.md](../agents/sso-dns.md) — Layer 0/1/2 table, `protectedVHost` semantics, double-auth rule
- [caddy.md](./caddy.md) — the `protectedVHost` renderer calling `forward_auth`
