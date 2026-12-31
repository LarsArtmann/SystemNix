# Superb plan, execution one: three premises died, the gate binary was born

- **Date:** 2026-12-07 14:22
- **Plan:** `docs/planning/2026-12-07_09-41_SUPERB-nix-native-domain-layout-one-gate-set.md` (marker: EXECUTING)
- **Workstreams worked:** W1 (split brains, 51% of the plan's value) and W2 (one gate binary, 64%).
- **Not touched:** W0 (owner-gated), W3-W8.

## a. Verdict in four lines

1. **Two of W1's three tasks had a false premise** and were closed as disproved with the evidence, not executed leniently. The one that held up was executed.
2. **Nothing was deleted that enforced anything.** That is the whole point: the plan's own guardrail 2 outranked its schedule.
3. **Three rules now run from one binary** (`todo-bulk`, `doc-links`, `pin-row-replacement`), each proven against its shell original.
4. **The check that runs them is now actually realized** — by the pre-commit hook and by CI's build list — which is the difference between coverage and the appearance of it.

## b. Executed

| Task           | Result                                                                                                                                                                                                     |
| -------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Tombstone      | Written, after `scripts/plan-marker.sh` was fixed (see §d)                                                                                                                                                 |
| **T01**        | `scripts/doc-freshness-check.sh` trashed. No caller since `flake/parts/checks/doc-counts.nix` (`flake.nix:1903`) replaced it; its `grep -c 'name ='` had already drifted from `builtins.length …endpoints` |
| **T04**        | `pkgs/systemnix-lint/README.md`: 10-row inventory with verified file:line callers, severity model, exit contract and the negative fixture each rule needs                                                  |
| **T05**        | Module (`go 1.26`, stdlib only), exit contract 0/1/2, rule registry, staged scoping, `-selftest` harness. `nix build .#systemnix-lint` green                                                               |
| **T07**        | Rule `todo-bulk`, 13 test legs                                                                                                                                                                             |
| **T08**        | Rule `doc-links`, 6 tests / 21 subtests, plus an opt-in shell-parity test                                                                                                                                  |
| **T10 (part)** | Rule `pin-row-replacement`, WARN-only, 4 shape legs                                                                                                                                                        |
| **T11 (part)** | `checks.systemnix-lint` created **and realized**: the hook builds it on eval-relevant commits, CI's build list names it                                                                                    |

## c. Disproved — and what replaced them

**T03 "retire the two shell twins of `lint-static` rules" — there are no twins.**

- `scripts/audit-textfile-tmp.sh`: classes A (fixed temp path), A2 (inline `.tmp` redirect), B (hardcoded `/run/secrets-rendered`), C (`mktemp` without an `EXIT` trap).
- `scripts/audit-shell-nullglob.sh`: A/B FAIL + C/D WARN — the signoz-query-lint phantom-green class.
- `flake/parts/checks/lint-static.nix` implements **neither**: `textfile-emission-lint` (:466) flags value-less metric echo lines; `module-shape-lint` (:221) greps `flake.nixosModules.<name> =`.
- Both shell gates are blocking pre-commit legs (`.githooks/pre-commit:90`, `:77`) and CI steps (`nix-check.yml:162`, `:155`).

Deleting them would have deleted the only implementation of two real gates. They are W2 inputs now.

**T02 "make `buildcache.nix` import the reap list" — different concepts, not duplicates.**

- `buildcacheDirs` (`buildcache.nix:61`): 12 mount-side dirs that `buildcache-init` mkdir/chown/chmod (sole consumer `:330`).
- `BUILDCACHE_REAP_CACHE_DIRS`/`_HOME_DIRS` (`scripts/lib/buildcache-reap-names.sh`): a home-path inventory.
- Measured: 5 names shared, 7 mount-only, 4 reap-only. No import direction preserves behaviour.
- Third list `KNOWN_CACHE_ENTRIES` (`das-link-recovery-check.sh:56`, 19 names) = those 12 + 7 benign residents; `check-buildcache-known-parity.sh` compares only the mount list against it, one-directionally, and its selftest never executes in CI (`--no-build` everywhere; CI's build list does not name it).

Re-shaped onto the manifest bridge in the plan; not executed, because deleting the parity script before proving the derived list would be the same mistake in the other direction.

**T22 sharpened by measurement.** The DNS "three sources" are already one file: all four consumers import `platforms/common/dns-local.nix` (`dns-blocker-config.nix:34`, `rpi3/default.nix:13`, `caddy.nix:536`, `integration.nix:46`). The real gap is that the 52-name list is hand-kept and `integration.nix:582` asserts only `registry ⊆ list`, so an exempt subdomain is undeclared. A parallel session is already executing that (visible in the eval warning "integration subdomain(s) without catalog entries … paperless").

## d. Tooling bug found by executing the plan

`scripts/plan-marker.sh` printed "marker written" while writing nothing for every plan whose header uses the bullet form (`- **Created:** …`) — the shape every plan has used since December. Both regexes now tolerate the list marker, and the inserted tombstone keeps it.

## e. Parity evidence, first-hand

| Rule                  | Evidence                                                                                                                                                                                                                             |
| --------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `todo-bulk`           | Shell and binary agree on 0 / 50 / 51 / owner override / two batches of 30 / 40 ticked / no git (7 cases). Staged scope: 51 staged rows fail, an unrelated staged file passes while the queue is dirty                               |
| `doc-links`           | `SYSTEMNIX_LINT_DOCLINKS_GATE=. go test -run TestShellGateParity`: 132 living docs, 4,124 links, 0 findings, shell exit 0. On a scratch copy with three injected breaks both report the same three file-target pairs and both exit 1 |
| `pin-row-replacement` | 4 shape legs including the 24-hour window; WARN-only, so the run's exit code stays 0                                                                                                                                                 |

Deliberate difference: an unreadable living doc ends the run (exit 2) where the shell produced a false `BROKEN-ANCHOR`.

## f. Corrections made outside the plan

1. **The tree was red on a foreign breakage.** The "CI Runner Cache Cap" alert description interpolated the trim timer's unit name, which is systemd-escaped (`forgejo-runner-evo\x2dx2-cache-trim`), putting a backslash into a Gatus alert description — the class that took all monitoring down for 70+ minutes in the 2026-10-12 incident. The exact name stays in `runnerCacheTrimService` for operator commands; the alert now points at it. Verified by rendering the description: no backslash, no quote.
2. **`doc-counts` re-stamped twice.** Gatus endpoints 333 → 332 (a foreign stamp over-counted infra-health by one; that module carries exactly two registry checks) and then 332 → 333 when the wave landed another endpoint inside the same hour. Packages 61 → 62 because `systemnix-lint` is a package. Both verified by building `checks.doc-counts`, not by trusting the edit.
3. **A 1.8 MB compiled binary** was swept into a daemon commit from the Go source directory. Removed, `.gitignore`d there, and the agents were told not to build into it.

## g. The finding that outranks the plan

Only **2 of the 10** inventoried gates are reachable from `nix flake check`, and **neither of those two derivations is ever built**: `.githooks/pre-commit:563` and every workflow pass `--no-build`, and CI's explicit build list (`nix-check.yml:106-118`) named neither. For those two the repository had evaluation coverage, not enforcement.

That is why `checks.systemnix-lint` is wired into a build in both places rather than merely declared. A green evaluation of a check whose logic never runs is the defect, one layer up.

## h. Next, in order

1. **Switch the pre-commit legs to `systemnix-lint -staged`** for the three ported rules, then delete `scripts/check-todo-bulk.sh` and `scripts/check-doc-links.sh` in the same commit as their wiring — never before (guardrail 2).
2. **Port the two that hold the incident classes**: `audit-shell-nullglob.sh` (signoz phantom green) and `audit-textfile-tmp.sh` (crowdsec 0600, forgejo textfile classes). Both need the `nixlex` reuse from `pkgs/nix-import-lint`, which is the one non-trivial piece.
3. **Port `serviceconfig-merge`** — the freeze #68 shallow-merge class — and make the offenders visible in `nix flake check` rather than only in the hook.
4. **Port `todo-system`** (569 lines, 8 legs) last among the tree rules, and `go-deps` / `history-secrets` after it (both need network or python).
5. **T12**: the `systemnixlint` negative-test group that neuters each rule in turn.
6. **T02** on the manifest bridge, with parity proof before deleting the parity script.
7. **W0 stays the owner's**: red CI on private-input auth and two live keys in history. No amount of gate writing changes that; it is why the plan ranks T00 first.

## i. Harvest decision (recorded, not skipped)

The plan's §h items are the follow-ups of this session, and they are **deliberately not harvested as
queue rows**. Two reasons, both mechanical: the queue is over its ratchet cap (`BACKLOG_MAX_OPEN`), and
the plan in `docs/planning/` is a live artifact whose Table A/B already carries each item with a
done-when, so minting parallel rows would create exactly the queue↔library drift the intake rules
forbid. Nothing was closed either: no open queue row was resolved by this pass (the two
`buildcache-known-parity` rows were already ticked before it).
