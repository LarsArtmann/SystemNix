# Forward-auth doctrine — who authenticates a subdomain

> Rule: **exactly one auth layer per subdomain.** Either the app owns
> authentication natively, or Caddy's `protectedVHost` (oauth2-proxy
> forward-auth) owns it — never both, never neither-for-external.

## The decision

When a service registers a dashboard subdomain (integration registry,
`modules/nixos/services/README.md`):

1. **Does the app speak OIDC natively** (a Pocket ID client, its own login
   page/session)? → register a **`plain` vHost**. The app is the single
   auth layer. `protectedVHost` on top puts a **second gate in front of the
   app's own login**: a client outside the LAN signs in at oauth2-proxy
   first and then at the app (Pocket ID again, or the app's own passkey),
   and a client that cannot carry the forward-auth cookie (a native mobile
   app, an API key) never reaches the app at all. "Belt and braces" here is
   a second auth layer, not extra safety.
2. **Does the app have no native user auth** (metrics UIs, internal tools
   with no accounts)? → register a **`protected` vHost**
   (`modules/nixos/services/caddy.nix`, `forwardAuth` applies to `@external`
   only — LAN clients pass through unfettered by design).
3. **Public-by-design** (landing pages, health probes)? → `plain`, no auth
   anywhere, and say so in the registry row so audits do not "fix" it.

## The counter-examples (`plain` on purpose)

- **paperless** — native OIDC via Pocket ID (django-allauth, Layer 1).
  The blind-spot row in `caddy.nix` (`registryBlindSubdomains`) documents
  why its hand-written vHost is plain: `protectedVHost` would double-auth.
- **browser-history** — upstream module handles OIDC natively (passkeys
  disabled server-side since 2026-10-16); the server entry in
  `modules/nixos/services/browser-history.nix` replaces the registry's
  protected default with a plain vHost for exactly the redirect-flow reason.
- **gatus** — has a Pocket ID client (`services.integration.gatus.oidc`) and
  a plain vHost. This document listed it as the positive case for
  `protectedVHost` until 2026-12-10, which was wrong.

## The two apps that broke the rule (plain since 2026-12-10)

- **immich** — native OIDC (password login disabled) behind a `protected`
  vHost, documented as the one "deliberate hybrid". A client outside the
  LAN passed two gates, and the mobile app off the LAN could not reach the
  API: an off-LAN probe of the unauthenticated `/api/server/ping` answered
  302 to the oauth2-proxy sign-in (2026-12-10 02:39).
- **reports-system** — native Pocket ID sign-in since generation 1040; the
  gateway stayed only because the single admin slot was unclaimed, and that
  account exists since 2026-12-06 19:26.

Both sat on a prose rule for weeks. The rule is now an eval assertion (see
Enforcement).

## The positive case

- **signoz** — no internal auth at all (impersonation mode; OIDC is
  Enterprise-only). The oauth2-proxy forward-auth gate IS the auth layer
  for clients outside the LAN. This is what `protectedVHost` is for.
- **searxng** — no accounts of any kind. Same shape.

## Orthogonal: startup gating is not request auth

`lib/mkOidcGate` (ExecStartPre probing Pocket ID + DNS + TLS) orders service
STARTUP behind the OIDC stack being reachable — it authenticates nothing at
request time. A service can use `mkOidcGate` and `plain` vHost together
(browser-history does: gate for boot ordering, native OIDC for requests).

## Enforcement

Since 2026-12-10 the first half of the rule is checked at eval time:
`modules/nixos/services/integration.nix` fails every evo-x2 eval on a
registry entry that registers a Pocket ID client (`oidc`) behind
`vHost.layer = "protected"` (`oidcBehindForwardAuth`; negative leg
`CASES=authlayer bash scripts/negative-test-lints.sh`). The second half — an
auth-less app with `plain` reachable externally — is still a review
question: fix the row, not the audit.
