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

**Doppler eliminated**:

- No self-hosting option (SaaS only)
- Not suitable for local/offline infrastructure

### Revisit 2026-12-11: Infisical homelab license

Infisical announced a free homelab license on 2026-12-10 ([announcement](https://infisical.com/blog/infisical-homelab-license), [program page](https://infisical.com/homelab)). It was checked against this decision one day later. **Decision unchanged: sops-nix stays the secret store.**

The license turns on the paid self-hosted features (secret rotation, dynamic secrets, OIDC and SAML SSO, LDAP, custom roles, folder-level access, point-in-time recovery, honey tokens, approval workflows, temporary access, secret scanning) on a self-hosted instance. It is limited to 10 identities (users and machines combined), to non-commercial use, and to one year, renewed by re-taking a 30-question exam. It needs an Infisical community account and an OpenPGP key.

| Reason for deferring | State on 2026-12-11 |
| --- | --- |
| Paid features | Unlocked, but they cover little of this estate. At most 4 of 102 key names in `platforms/nixos/secrets/` belong to a class Infisical has a rotation template for: `openrouter_api_key`, `geometrikks_db_password` (PostgreSQL), and the two GCP service-account keys `signoz_gcp_credentials_json` and `discordsync_gcs_credentials`. |
| PostgreSQL, Redis, 4 GB+ RAM | Unchanged. The docs ask for 2 to 4 cores and 4 to 8 GB per instance, PostgreSQL 14 or later, and a persistent Redis. |
| Running service needed for secret access | Unchanged, with one more dependency. The key shape shown on the page is an online key in the source, so the instance resolves its features from Infisical's license server, and an instance that starts without reaching it comes up with the free feature set (`ee/services/license-policy/service.ts`, `resolveInstanceEntitlements`). Unverified: no key was held. |
| No NixOS integration | Unchanged. nixpkgs at `2786a2a72` ships only the CLI (`pkgs/by-name/in/infisical`, "Official Infisical CLI"). The server ships as Docker images, a Helm chart or a `.deb` or `.rpm` package; no NixOS module was found in nixpkgs. |
| Trigger: more than ~20 services | Met long ago (44 secret files, 88 declared secrets on evo-x2 on 2026-12-04) without a revisit. The count was never the reason to move. |

Constraints the license adds:

- **10 identities.** The unlicensed self-hosted edition has no identity cap in the source (`identityLimit: null` in `ee/services/license-policy/default-features.ts`). A machine identity can hold several auth methods, so more than 10 services can share them, but they then share permissions.
- **Non-commercial use only.** Whether this estate qualifies is an owner question: `bank-sync*.yaml`, `crm.yaml` and `geometrikks.yaml` hold credentials of projects that may be commercial. Any secret that does not qualify would stay in sops, which means two secret stores.
- **Delivery at service start.** Rotation and dynamic secrets reach a service only if it fetches its secrets when it starts. These services read files rendered at activation, and Infisical has no sync target that writes sops files. Fetching at start would put Infisical, its database, its cache and the license server in front of every consuming service at boot, including DNS and the IdP that Infisical logs in through. `rpi3-dns` (885 MiB RAM, the DNS failover peer) decrypts its two files with its own host key and cannot run the server.

A web UI with passkey SSO is the one thing the license would add for this estate today, and it does not outweigh the constraints above. Of the five triggers in the Decision section, the count trigger carries no weight any more; revisit when a second person needs scoped access to secrets, when a rotation requirement covers credentials Infisical has a template for, or when upstream ships NixOS packaging for the server.

Sources, read on 2026-12-11: the program page and the announcement as raw HTML; the docs pages for system requirements, enterprise licensing, the Linux package, the agent and secret rotation; `backend/src/domains/platform/license/` at `Infisical/infisical` main (`license-key.ts`, `ee/services/license-policy/service.ts`, `default-features.ts`, `ce/models/plan.ts`); nixpkgs at `2786a2a72`. The license's own entitlements come from Infisical's license server and are not in the open-source tree. Whether the license includes audit logs is not stated on the page.

## Decision

**Use sops-nix** as the secrets management solution for NixOS configurations.

**Consider Infisical** if any of the following emerge:

- Multiple users needing secret access
- CI/CD pipelines requiring dynamic secret injection
- Need for secret rotation or audit logging
- More than ~20 services requiring managed secrets
- Desire for a web UI to browse and manage secrets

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

**Decision Record Owner:** SystemNix Architecture Team
**Last Updated:** 2026-12-11
**Next Review:** When secret management needs exceed single-user file-based workflow
