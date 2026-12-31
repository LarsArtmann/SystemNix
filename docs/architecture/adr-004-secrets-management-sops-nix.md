# ADR-004: Secrets Management with sops-nix

## Status

**Accepted** - Revisit if secret management needs grow

## Date

2026-03-29

## Context

### Problem Statement

The NixOS configuration manages secrets (API tokens, service credentials) via plain-text files like `~/.config/gitea-sync.env`. This approach:

- Cannot be committed to version control
- Has no encryption at rest
- Lacks audit trail or rotation capabilities
- Requires manual setup on each machine

### Alternatives Considered

| Solution      | Type             | Self-Hosted    | NixOS Native  | Offline | Resource Overhead           |
| ------------- | ---------------- | -------------- | ------------- | ------- | --------------------------- |
| **sops-nix**  | File encryption  | N/A            | Yes (module)  | Yes     | Negligible                  |
| **agenix**    | File encryption  | N/A            | Yes (module)  | Yes     | Negligible                  |
| **Infisical** | Secrets platform | Yes            | No (CLI only) | No      | 4GB+ RAM, PostgreSQL, Redis |
| **Doppler**   | Secrets platform | No (SaaS only) | No (CLI only) | No      | N/A                         |

### Evaluation

**sops-nix** selected over agenix:

- Supports age, GPG, and SSH key encryption (agenix is age-only)
- First-class `EnvironmentFile` integration with systemd (matches existing Gitea pattern)
- Supports dotenv, YAML, JSON, INI, and binary formats
- Template support for embedding secrets into config files
- Multi-recipient encryption (one encrypted file, multiple machines)
- Larger community adoption and more mature codebase

**Infisical deferred** for potential future use:

- Web UI, secret rotation, audit logs, RBAC, and SDKs are compelling features
- Self-hostable but requires PostgreSQL, Redis, and 4GB+ RAM
- Adds a running service dependency for secret access (offline-unfriendly)
- Appropriate if needs grow to team collaboration, CI/CD integration, or many services
- Can coexist alongside sops-nix if adopted later
- Revisited 2026-12-11 after Infisical published a homelab license: decision unchanged, see the Appendix

**Doppler eliminated**:

- No self-hosting option (SaaS only)
- Not suitable for local/offline infrastructure

## Decision

**Use sops-nix** as the secrets management solution for NixOS configurations.

**Consider Infisical** if any of the following emerge:

- Multiple users needing secret access
- CI/CD pipelines requiring dynamic secret injection
- Need for secret rotation or audit logging
- More than ~20 services requiring managed secrets
- Desire for a web UI to browse and manage secrets

The state of these triggers on 2026-12-11 is recorded in the Appendix.

## Consequences

### Positive

- Secrets encrypted at rest in the git repository
- Decryption happens at `nixos-rebuild` time (no running services needed)
- Works offline with no external dependencies
- Maps directly to existing `EnvironmentFile` patterns in systemd units
- age keys derivable from SSH host keys (minimal key management)

### Critical: SSH Host Key Backup Requirement

**The SSH host key `/etc/ssh/ssh_host_ed25519_key` is the master decryption key for ALL sops-nix secrets. Loss of this key means ALL secrets become permanently undecryptable.**

A **3-2-1 backup** must be established:

| Rule                  | Requirement             | Implementation                             |
| --------------------- | ----------------------- | ------------------------------------------ |
| **3** copies          | Production + 2 backups  | evo-x2 machine + USB drive + cloud storage |
| **2** different media | Different storage types | Local SSD + USB/Cloud                      |
| **1** offsite         | Geographic separation   | Cloud storage (e.g., Backblaze B2, S3)     |

Files to back up:

- `/etc/ssh/ssh_host_ed25519_key` (private key — **NEVER commit to git**)
- `/etc/ssh/ssh_host_ed25519_key.pub` (public key — for reference)

**Status: NOT YET IMPLEMENTED** — Must be completed before relying on sops-nix for production secrets.

### Negative

- No secret rotation (must re-encrypt manually)
- No web UI for browsing secrets
- No audit logging of secret access
- Single-user focused (no collaboration features)

### Migration Path

1. Add `sops-nix` as flake input
2. Generate age key from SSH host key
3. Create `.sops.yaml` with creation rules
4. Migrate `~/.config/gitea-sync.env` to encrypted sops file
5. Update Gitea systemd service to use `config.sops.secrets.*.path`
6. Repeat for other services as needed

## References

- [sops-nix GitHub](https://github.com/Mic92/sops-nix)
- [Infisical Self-Hosting Docs](https://infisical.com/docs/self-hosting/overview)
- [NixOS Wiki: Secret Management Comparison](https://wiki.nixos.org/wiki/Comparison_of_secret_managing_schemes)

## Related Decisions

- ADR-001: Home Manager for Cross-Platform Configuration
- ADR-003: Ban OpenZFS on macOS (platform-specific scoping precedent)

---

## Appendix: Infisical Homelab License (2026-12-11)

Infisical announced a free homelab license on 2026-12-10. It was checked against this decision one day later. **The decision stands: sops-nix stays the secret store.** The license changes what the paid features cost. It changes none of the reasons for deferring Infisical, and it adds three constraints of its own. Two of the triggers in the Decision section are met today, the count of services and the need for rotation. Neither moves the decision: the count was never a reason, and the credentials this estate needs to rotate are outside what Infisical can rotate.

### What the license is

| Term                         | Value                                                                                                                                                         |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Features on the program page | Secret rotation, dynamic secrets, SSO with OIDC or SAML, LDAP, custom roles, folder-level access.                                                             |
| Features in the announcement | Advanced access controls, secret rotation, point-in-time recovery, dynamic secrets, honey tokens, SSO, approval workflows, temporary access, secret scanning. |
| Identities                   | 10, users and machine identities combined.                                                                                                                    |
| Use                          | Non-commercial only, self-hosted, on hardware or accounts you control.                                                                                        |
| Term                         | One year from passing the exam. Renewed by re-taking the exam; renewal opens 90 days before expiry.                                                           |
| Exam                         | 30 multiple-choice questions from the Infisical docs, 45 minutes, 80% to pass, open book.                                                                     |
| To obtain                    | An Infisical community account and an OpenPGP key. The license arrives by email, encrypted to that key.                                                       |
| After expiry                 | Infisical keeps running and the licensed features stay off.                                                                                                   |

### Why the decision stands

| Reason for deferring                     | State on 2026-12-11                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| ---------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Paid features                            | They cover little of this estate. Infisical lists 33 rotation templates. At most 4 of 102 key names in `platforms/nixos/secrets/` belong to a class one of them handles: `openrouter_api_key`, `geometrikks_db_password` (PostgreSQL), and the two GCP service-account keys `signoz_gcp_credentials_json` and `discordsync_gcs_credentials`. The backlog points the same way: about 30 open rows are credential rotations, and Infisical has a template for one of the credentials they name. |
| PostgreSQL, Redis, 4 GB+ RAM             | Unchanged, and larger than the table in Context says. The docs' small deployment is 2 cores and 4 GB for each of 2 or more instances, PostgreSQL with 8 GB RAM and 100 GB disk, and Redis with 4 GB RAM and 30 GB SSD.                                                                                                                                                                                                                                                                        |
| Running service needed for secret access | Unchanged, with two more hard dependencies. Infisical does not start without Redis. An online license resolves its features from Infisical's license server, and an instance that starts without reaching it comes up with the free feature set.                                                                                                                                                                                                                                              |
| No NixOS integration                     | Unchanged. nixpkgs at `2786a2a72` ships only the CLI. The server ships as Docker images, a Helm chart or a `.deb` or `.rpm` package, and no NixOS module was found in nixpkgs. Docker was removed from these hosts on 2026-10-08, so running the server means packaging it in this flake.                                                                                                                                                                                                     |
| Trigger: more than ~20 services          | Met long ago (44 secret files, 88 declared secrets on evo-x2 on 2026-12-04) without a revisit. The count was never the reason to move.                                                                                                                                                                                                                                                                                                                                                        |

### Constraints the license adds

- **10 identities.** The unlicensed self-hosted edition has no identity cap in the source (`identityLimit: null` in `ee/services/license-policy/default-features.ts`). A machine identity can hold several auth methods, so more than 10 services can share them, but they then share permissions.
- **Non-commercial use only.** Any secret that does not qualify would stay in sops, which means two secret stores. See the open question below.
- **Delivery at service start.** Rotation and dynamic secrets reach a service only if it fetches its secrets when it starts. These services read files rendered at activation by sops-nix, and Infisical has no sync target that writes sops files. Fetching at start would put Infisical, its database, its cache and the license server in front of every consuming service at boot, including DNS and the IdP that Infisical logs in through. `rpi3-dns` (885 MiB RAM, the DNS failover peer) decrypts its two files with its own host key and cannot run the server.

### State of the triggers in the Decision section

| Trigger                                            | State on 2026-12-11                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| -------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Multiple users needing secret access               | Not met.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| CI/CD pipelines requiring dynamic secret injection | Not met.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| Need for secret rotation or audit logging          | Met for rotation, and Infisical does not relieve it. About 30 open rows in `docs/todo/*.md` are credential rotations: a key-rotation nag open on the owner since 2026-09-11, a 13-row work stream on the home-grown Pocket ID client-secret auto-rotation (`services.pocket-id.autoRotation`), and single-credential rotations blocked on the owner across `docs/todo/services.md`. Infisical has a template for one credential these rows name, the GCP service-account key. It has none for Pocket ID client secrets, Paperless, Forgejo, Stalwart, StorageBox, the gateway PSK, Netbird setup keys, or the zai, Gemini and Context7 API keys. No open row asks for audit logs of secret reads. |
| More than ~20 services requiring managed secrets   | Met, and retired as a reason.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| Desire for a web UI to browse and manage secrets   | The license would meet it: it adds SSO to the self-hosted web UI, and that is the one thing it would add for this estate today. Whether a UI is wanted is the owner's call.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |

Method, 2026-12-11: open rows in `docs/todo/*.md` whose title contains `rotat`, then read by hand; `TODO_LIST.md` mirrors them as one-liners. 43 rows match. About 30 are credential work, the rest log and journal rotation. No row asks for dynamic secrets or for audit logs of secret reads.

### Verification status

| Claim                                                                                                                                                        | Status                                                                                  | Source                                                                                                       |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------ |
| License terms: 10 identities, non-commercial, one year, exam, community account, OpenPGP key                                                                 | Verified                                                                                | Program page and announcement, raw HTML, 2026-12-11                                                          |
| Small deployment sizes                                                                                                                                       | Verified                                                                                | Docs, system requirements                                                                                    |
| Infisical does not start without Redis; licensed features go off after expiry                                                                                | Verified                                                                                | Docs, system requirements and enterprise licensing                                                           |
| Server packaging: Docker images, Helm chart, `.deb`, `.rpm`                                                                                                  | Verified                                                                                | Docs, self-hosting overview and Linux package                                                                |
| nixpkgs ships the CLI only                                                                                                                                   | Verified at `2786a2a72`                                                                 | `pkgs/by-name/in/infisical/package.nix`                                                                      |
| No NixOS module for the server in nixpkgs                                                                                                                    | Searched, not found                                                                     | by-name listing, three `nixos/modules/services` listings, code search                                        |
| The homelab key is an online key                                                                                                                             | Inferred, no key held                                                                   | Key shape on the page (`hl_`), and `license-key.ts`: any key that is not a signed base64 JSON blob is online |
| An online license that cannot reach the license server at start falls back to the free feature set; a failed refresh of a running instance keeps the license | Read, not run                                                                           | `ee/services/license-policy/service.ts`, `ce/services/license/service.ts`                                    |
| The unlicensed self-hosted edition has no identity cap                                                                                                       | Read, not run                                                                           | `default-features.ts`, `ce/models/plan.ts`                                                                   |
| The license includes audit logs, or has an offline variant                                                                                                   | Not stated: "audit" and "offline" appear on neither page                                | grep over both raw pages                                                                                     |
| What the license enables exactly                                                                                                                             | Not in the open-source tree; the entitlements come from Infisical's license server      | `backend/src/domains/platform/license/` at `Infisical/infisical` `2dd4b5c`                                   |
| Rotation templates and sync targets                                                                                                                          | Verified: 33 templates, no sync target for sops or git files                            | Docs index, 2026-12-11                                                                                       |
| Overlap with this estate                                                                                                                                     | Verified from key names and consumers: at most 4 of 102. By backlog rows: 1 of about 30 | This repo, 2026-12-11                                                                                        |
| Home-grown Pocket ID client-secret auto-rotation is in tree                                                                                                  | Verified in the tree; live state not probed                                             | `modules/nixos/services/pocket-id.nix`, `scripts/pocket-id-auto-rotate.sh`                                   |

### Open question for the owner

Is any part of this estate commercial? `bank-sync*.yaml`, `crm.yaml` and `geometrikks.yaml` hold credentials of projects that may be. The agreement covers "your own non-commercial projects", and the announcement says "This program is intended for home use only." If part of the estate is commercial, the license cannot cover all of it.

### When to revisit

Revisit when a second person needs scoped access to secrets, when a rotation requirement covers credentials Infisical has a template for, or when upstream ships NixOS packaging for the server. Until then the gaps listed under Negative stay open. The single-credential rotations in the backlog are blocked on owner actions at the providers and on two open decisions about agent write access to sops files (`Decide agent sops-write capability` and `Add lars personal age key to .sops.yaml key_groups`, both in `docs/todo/security.md`). Neither blocker is the choice of secret store.

### Sources

All read on 2026-12-11.

- [Program page](https://infisical.com/homelab) and [announcement](https://infisical.com/blog/infisical-homelab-license), as raw HTML.
- Docs: [system requirements](https://infisical.com/docs/self-hosting/configuration/requirements), [enterprise licensing](https://infisical.com/docs/self-hosting/ee), [self-hosting overview](https://infisical.com/docs/self-hosting/overview), [Linux package](https://infisical.com/docs/self-hosting/deployment-options/native/linux-package/installation), [Infisical Agent](https://infisical.com/docs/integrations/platforms/infisical-agent), [machine identities](https://infisical.com/docs/documentation/platform/identities/machine-identities), [secrets management index](https://infisical.com/docs/_llms/products/secrets-management.txt).
- Source: `backend/src/domains/platform/license/` in `Infisical/infisical` at `2dd4b5c` (`AGENTS.md`, `ee/services/license-policy/license-key.ts`, `ee/services/license-policy/service.ts`, `ee/services/license-policy/default-features.ts`, `ce/services/license/service.ts`, `ce/models/plan.ts`).
- nixpkgs at `2786a2a72`: `pkgs/by-name/in/infisical/package.nix`.
- This repo: `platforms/nixos/secrets/` (key names only) and [docs/agents/secrets.md](../agents/secrets.md).

---

**Decision Record Owner:** SystemNix Architecture Team
**Last Updated:** 2026-12-11
**Next Review:** When secret management needs exceed single-user file-based workflow; the Appendix lists when Infisical comes back into play
