# Reports version: the Gatus check was red from its first evaluation; the fix is in the tree and not live

**Task:** 000001a222e6d364dd93749de32300000000 (fix task of incident `4647b85ccc74e831`, "Gatus health check failing: Productivity/Reports version") - 2026-11-29 04:51 CET
**Runs:** the first run (00:00 to 00:30) was cut by the queue's 30-minute task deadline while it waited on the verify gate (`tq show`: `task.failed` 00:30:05, class transient, stage agent). The fix and its proof were complete by 00:14. The continuation (04:31, the owner's session) re-read every result, recovered the gate's exit code, and refined the second condition (`5e4f82cd9`, 05:00).

## 1. Root cause

The service was healthy the whole time. The check was wrong from the day it was written.

| Fact                   | Probe                                                                                                          | Result                                                                                                                                                                                                                            |
| ---------------------- | -------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| The route Gatus probes | eval of `services.gatus-config.extraEndpoints` (00:03)                                                         | `http://127.0.0.1:8113/version`, conditions `[STATUS] == 200` and `[BODY] == pat(reports-system *)`, no request headers                                                                                                           |
| What the route answers | loopback GET, 00:04 and 04:33:36                                                                               | `200`, `application/json`, 163 bytes, identical both times: `{"service":"reports-system","version":"0.26.0","git_commit":"ce4abf1cd9ad537df65390a31d458c685d75989b","build_time":"2026-11-28T06:14:06Z","go_version":"go1.27.3"}` |
| How `pat()` matches    | gatus 5.38.0 source, `pattern/pattern.go:9-20`                                                                 | `filepath.Match` over the whole body: the pattern only fits a body that starts with `reports-system`                                                                                                                              |
| Why the body is JSON   | reports-system at the locked rev `ce4abf1`, `internal/httputil/negotiate.go:8-21`                              | no Accept header, or `*/*`, answers JSON; the text form `reports-system <version>, commit ...` needs a browser Accept header                                                                                                      |
| What Gatus sends       | gatus 5.38.0, `config/endpoint/endpoint.go:581-586`; the string `"Accept"` appears in no Go file of its source | only the endpoint's configured headers, so no Accept header                                                                                                                                                                       |
| When it fired          | `journalctl -u gatus` since 11-28 16:40                                                                        | two lines, both at 17:00:32: "Sending initial discord alert ... endpoint=Reports version ... TRIGGERED", and the same for the custom (relay) alert. No resolved line since                                                        |

The comment above the old condition said the body is text, `<service> <version>`. That form exists, but only for a browser. The pattern fit a body Gatus never receives, so the check failed on every evaluation since Gatus first carried it (its restart at 16:49:40, quoted from the 17:03 report).

## 2. The fix (in tree, carried by daemon commits)

| Commit                   | File                                        | Change                                                                                                                                                                                                                                                                                                                                 |
| ------------------------ | ------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `313f1ccaa`, `5e4f82cd9` | `modules/nixos/services/reports-system.nix` | conditions are now `[BODY] == pat(*"service":"reports-system"*)` and `[BODY] == pat(*"git_commit":"*)`; the comment states the JSON negotiation; the alert text covers both failure modes. The first commit tied the second condition to the key order (`"version":"*"git_commit":"`); the refinement makes it the presence of one key |
| `313f1ccaa`, `5e4f82cd9` | `docs/services/reports-system.md`           | the check table row no longer cites the text pattern                                                                                                                                                                                                                                                                                   |
| `bfeec4dc4`              | `docs/agents/monitoring.md`                 | one bullet: `pat()` matches the whole body, a substring check must open with `*`                                                                                                                                                                                                                                                       |

Why the second condition: upstream's `VersionResponse.GitCommit` is `omitempty` (`internal/handlers/health_handler.go:88-94` at `ce4abf1`) and an unstamped build reports version `dev` with no commit (`flake.nix:241-249`). So a present `git_commit` is what makes the check's stated purpose true ("build metadata is stamped"). The old pattern never proved it. Limit, by the glob's nature: the condition is a presence check, so a body with `"git_commit":""` would pass. Upstream's `omitempty` is what makes presence mean stamped.

## 3. Verification

Every harness run used the deployed gatus binary, `/nix/store/lfc1wz83jb8059vhjpnqhs3wz9kmpfgb-gatus-5.38.0`, on loopback against a mock that serves the bodies named below. Harness and outputs: `~/.cache/reports-version-gatus/`.

| Claim                                   | Body                                                                                             | Result                                                                  |
| --------------------------------------- | ------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------- |
| The old pattern fails the live body     | the byte-exact `/version` body                                                                   | `success=false`, failed condition `[BODY] ... == pat(reports-system *)` |
| The old pattern fits only the text form | `reports-system 0.26.0, commit ce4abf1..., built ... (go1.27.3)`                                 | `success=true`                                                          |
| The final conditions pass the live body | the byte-exact `/version` body; conditions read from the eval output of 05:02, not typed by hand | `success=true`                                                          |
| The final conditions can fail           | service `other-system`                                                                           | `success=false` on the service condition                                |
| The final conditions can fail           | unstamped build: `{"service":"reports-system","version":"dev","go_version":"go1.27.3"}`          | `success=false` on the git_commit condition                             |
| A new field does not break them         | a `build_host` key between `version` and `git_commit`                                            | `success=true`                                                          |
| The limit above is real                 | `{"service":"reports-system","version":"dev","git_commit":"","go_version":"go1.27.3"}`           | `success=true`                                                          |

| Gate                          | Probe                                                                                                   | Result                                                                                                                                                       |
| ----------------------------- | ------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Rendered config after the fix | `nix eval .#nixosConfigurations.evo-x2.config.services.gatus-config.extraEndpoints` (00:07 and 05:02)   | the final conditions verbatim as in section 2; the alert text carries no quote or backslash                                                                  |
| Pattern lint                  | the three `pat()` legs of `gatus-pattern-lint` (`flake/parts/checks/lint-static.nix`), replayed by grep | all three pass                                                                                                                                               |
| Formatting                    | `nix fmt -- <file>`, one call per file                                                                  | 0 changed in each                                                                                                                                            |
| Verify gate                   | `nix flake check --no-build --keep-going` in a detached worktree                                        | rc=0 and `all checks passed!` twice: at `9a90225c1` (04:32:50 to 04:41:01) and at `5e4f82cd9`, the refined fix (05:03:37 to 05:20:58); 0 error lines in both |

Not verified: Gatus's stored results. Its API answers `401` to an unauthenticated loopback read and its database is root-only, so "still red" rests on the journal (one alert, no resolve) and on the unchanged generation.

## 4. A second fix, outside the dispatch (another session's unit)

The verify gate was red before this fix. `nix flake check --no-build` at 00:1x failed on `systemd-shape-audit: unit-level script option(s) nested inside serviceConfig: btrbk-forgejo-clean`. Commit `7d932e9bb` (11-28 20:37, another session) had replaced `ExecStart` with `script` inside `serviceConfig` of `btrbk-forgejo-clean` (`modules/nixos/services/forgejo.nix`). That fails the assertion on every evo-x2 eval, so no deploy could run.

- Fix `2b78d9483`: `script` hoisted to the unit's top level, the fix the audit names. Eight lines moved, text unchanged.
- Probe: `nix eval .#nixosConfigurations.evo-x2.config.systemd.services.btrbk-forgejo-clean.serviceConfig` gives the keys `ExecStart, IOSchedulingClass, IOSchedulingPriority, Restart, RestartSec, TimeoutStartSec, Type, User`, no `script` key, and `ExecStart` is a unit-script store path.
- The gate in section 3 ran with this fix included.
- Once deployed, that unit runs `btrbk clean` nightly at 04:15, which is what the other session intended. This session did not deploy it either.

## 5. What is not done

- **Not live.** evo-x2 still runs generation 1034 (`c25v4icr…`; `/run/current-system` and the newest profile agree, 04:31). The check stays red until a deploy carries `5e4f82cd9`. After that, `journalctl -u gatus` shows a resolved line for `endpoint=Reports version`.
- **No deploy from this session.** `sudo -n true` answers rc=0 here, so this is a decision and not a capability limit: the shared tree carried four other sessions' uncommitted files at 04:4x, and a deploy ships the working tree.
- **Queue state:** attempt 1 burned at 00:30:05. The 01:07 claim was requeued at preflight on a dirty tree (a file of another session). The next claim finds the fix through `git log --since 1 day --name-only` (the heuristic commits in section 2 and `2b78d9483`) and through this report.

## §f Follow-ups

- §f.1 A lint leg for a `pat(` pattern that does not open with `*` (`gatus-pattern-lint`, `flake/parts/checks/lint-static.nix`). Deliberately not harvested as a queue row: outside this dispatch's "fix only the reported error" scope. The bullet in `docs/agents/monitoring.md` is the record until someone picks it up.
- §f.2 The deploy that makes the fix live. Deliberately not harvested as a row: it rides the next deploy of any session.
