# summit-planner: Pocket ID sign-in wired beside the passkeys, in tree, deploy blocked by host pressure and the CV build — status

**Scope:** owner directive 2026-12-04 ("if you think it's fine just make it work with OAuth"). Worked 07:00 → 12:00 CET. Companion report: `2026-12-04_01-08_summit-planner-lan-vhost-guard-posture-deploy-lane-unblock-status.md`.

## Verdict

The Pocket ID login is implemented, tested, built and pushed on both sides (upstream `fc876ef`, SystemNix HEAD). It is NOT deployed: no generation carries it and the Pocket ID client does not exist yet. The deploy lane is closed by two causes outside this work (section d).

## a) Done and verified

| # | Item                                                                                                                                                                                                                                                                                            | Evidence                                                                                                                                                                                                                     |
| - | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1 | Upstream: `identity.OIDCOptions` + `newFederatedProvider` (`internal/identity/identity.go`), flags `-oidc-issuer`, `-oidc-client-id`, `-oidc-client-secret-file`, `-oidc-redirect-url` (`cmd/summit-planner`); provider key `PocketID`; callback `<first -origin>/auth/oauth/PocketID/callback` | `go test ./...` all packages ok; `golangci-lint run ./cmd/... ./internal/identity/...` leaves only findings that predate the change (`New` cyclop 14 before, 15 after; `parseSecure` nilnil; `sessionSweepInterval`)         |
| 2 | Tests: half-configured provider rejected (`TestOIDCIncompleteIsRejected`, 4 legs); discoverable issuer yields `HasOAuth2` + `HasWebAuthn` and a login page carrying the button (`TestOIDCAddsFederatedLogin`); flag mapping (`TestOidcOptions`)                                                 | same run                                                                                                                                                                                                                     |
| 3 | vendorHash re-measured by hand (`nix/packages.nix:22`, `sha256-+PaEmx…QRI=`); `nix build .` green with `doCheck = true`                                                                                                                                                                         | build log, rc=0                                                                                                                                                                                                              |
| 4 | SystemNix module: registry `oidc` client (callback, launch URL, PKCE), `mkOidcGate` startup gate, `LoadCredential` + launcher script, `SSL_CERT_FILE`, `TimeoutStartSec=6min`, `clientConsumers` entry for rotation                                                                             | rendered unit text evaluated: the four gate deps in `After=`/`Wants=`, `LoadCredential=pocket-id-secret:/var/lib/pocket-id/client-secrets/summit-planner`, `ExecStart=<store>/summit-planner-launch`, `TimeoutStartSec=6min` |
| 5 | Lock floated `40cdc820` → `fc876efe`; docs: runbook Auth row, `integration-registry.md` row (`none` → `plain`), CHANGELOG                                                                                                                                                                       | `python3` lock read-back; `git log`                                                                                                                                                                                          |

## b) Not verified

- The end-to-end login against the live Pocket ID (needs the deploy: client, secret, vHost).
- The TLS trust of `auth.home.lan` from inside the hardened unit (`SSL_CERT_FILE` set, same posture as browser-history; unproven here).
- The rendered launcher script text was not read back (the store path of the earlier eval was garbage-collected before the read).
- §11 at the new lock: not run (section d.1).

## c) Design decisions

- Layer stays `plain` with the app's own OIDC (Layer 1): usermgmt has no impersonation mode, so forward-auth would double-auth.
- Secret by `LoadCredential`, not an env-file bridge: the unit runs as the primary user, Pocket ID's secrets dir is `0750 pocket-id`. A missing secret degrades to passkeys only with a journal line instead of a crash loop.
- The provider key is `PocketID` (the login page derives the label from it: "Sign in with PocketID").
- `go mod tidy` dropped the uncommitted dependency bumps that sat in summit-planner's `go.mod`/`go.sum` (not needed by the build; nothing consumed them).

## d) Deploy blockers

1. Host IO pressure: `/proc/pressure/io` some avg60 65.7, load 136 (11:52), the project daemon running several `go build` gates. Every deploy attempt today was refused with exit 12 (last 08:52:45). A further build now feeds the freeze class.
2. CV: lock rev `84b4b6d` still fails its go-modules build (two committed `.templ` files; the fix is uncommitted in CV, 25 dirty files). The toplevel build dies there. Owner of that root: the build-fix arc (`2026-12-04_11-45_build-fix-continuation-2-…`).

Neither is touched by this work.

## e) Next steps

1. Once CV is pushed and floated and pressure has drained: `bash scripts/pre-deploy-check.sh --section-11-only` (expect a fresh summit-planner go-modules FOD: already built locally at the same derivation inputs), then `bash scripts/deploy-when-quiescent.sh --fire`.
2. Post-deploy: `https://summit-planner.home.lan` login page shows "Sign in with PocketID"; `/auth/oauth/PocketID/begin` answers 303 to `auth.home.lan`; after the Pocket ID login the planner loads; `summit-planner` client visible in Pocket ID; journal line `Pocket ID sign-in enabled`.
3. Tick the queue row "summit-planner: wire Pocket ID OIDC login beside the passkeys" (`TODO_LIST.md` + `docs/todo/upstream.md`) only after step 2.
