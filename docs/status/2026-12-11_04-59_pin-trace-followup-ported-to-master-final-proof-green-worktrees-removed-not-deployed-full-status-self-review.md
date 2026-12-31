# Pin trace follow-up: hermes-agent lift and qmd v2.9.0 ported to master, final proof green (toplevel build, VM test, negative legs), scratch worktrees removed; master built not, CI probe unproven, nothing deployed; full status and self-review

_Date-time at report time: `date` → 2026-12-11 04:59 CET. Predecessor: [the 2026-12-10 21:38 report](./2026-12-10_21-38_pin-trace-answered-hermes-agent-lifted-qmd-v2.9.0-two-pins-stay-probe-was-deaf-fixed-proven-once-in-cache-worktree-not-ported-full-status-self-review.md), whose "not ported" and "final proof NOT run" this report supersedes. Scope: this session's work only (the four pin LIFT conditions, the `hermes-bump.yml` probe, their proof and port)._

## 0. One-line verdict

Both moves are in master and proven once on the ported change set: `hermes-agent` floats on `main` (lock `770108ef`, past v1.0.0), `qmd` is tag-pinned at v2.9.0, the eval trace lists the three pins that stay. Not deployed. The master toplevel was evaluated, not built. The weekly CI probe is fixed in tree and unproven in GitHub Actions.

## 1. What happened in this session (after the wait order)

| Step                          | Outcome                                                                                                                                             | Evidence                                                                                                                                                               |
| ----------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Draft report links re-pointed | 6 links in 4 files now name the 21:38 report; the 19:55 draft is gone                                                                               | `rg -c` 1 + 1 + 2 + 2                                                                                                                                                  |
| Final proof, quiescence-gated | gate opened 23:28:59 after 50 min of storm; keep-going toplevel build rc=0 (2m30s), hermes VM test rc=0, `CASES=inputpin` 4 passed / 0 failed       | `~/.cache/pin-update/final-proof-2/{status.log,final-toplevel.log,final-vmtest.log,final-inputpin-cases.log,final.diff}` (diff md5 `9c8e88222bffd36dfac569f9e90e5f3b`) |
| Store read after the build    | toplevel output valid (`9lc1ry00…`), its closure references `qmd-2.9.0-gpu` (`mlkz2h1i…`) and the hermes env                                        | `nix-store -qR` filtered                                                                                                                                               |
| Port                          | `git apply` of 12 of 13 files clean; `FEATURES.md` refused, its two rows replaced by hand and compared line for line                                | `0f40d677b` (daemon) for the eval-forced files; later daemon commits for the docs                                                                                      |
| Master eval                   | rc=0, trace = `nixpkgs-hermes`, `paperless-gpt-src`, `qmd v2.9.0`; `flake.lock` md5 `c06d43a806683a2c47eca0aad94928ed` equals the proven worktree's | `~/.cache/pin-update/master-verify/eval.log`                                                                                                                           |
| Formatter, parse              | `nix fmt --fail-on-change` rc=0 on the four Nix files; `nix-instantiate --parse` ok; `bash -n` ok                                                   |                                                                                                                                                                        |
| TODO gate                     | rc=0, no WARN naming my rows; 153 unharvested §f reports fleet-wide                                                                                 | `~/.cache/pin-update/master-verify/todo-gate.log`                                                                                                                      |
| Docs                          | CHANGELOG top entry; addendum at the top of `docs/status/README.md`; `pkgs/systemnix-lint/README.md:24` `hermes-bump.yml:43` → `:70`                | in tree                                                                                                                                                                |
| Cleanup                       | `wt-final`, `wt-hermes`, `wt-qmd` removed; logs kept in `~/.cache/pin-update/`                                                                      | `git worktree list`                                                                                                                                                    |

## a) Fully done

- The four LIFT conditions answered with probes (21:38 report): `hermes-agent` liftable, `qmd` bumpable, `nixpkgs-hermes` stays (patchelf 0.15.2 at `f13cc226`), `paperless-gpt-src` stays (v0.31.0 newest).
- `hermes-agent`: URL `?ref=main`, lock at `770108ef`, `dingtalk` extra dropped, allowlist row removed with a dated record.
- `qmd` v2.8.3 → v2.9.0: lock, allowlist text, negative-test anchor, package header.
- `hermes-bump.yml` probe fix (`9002a704b`), local replay 5/5.
- Final proof of the lifted form: build, VM test, negative legs.
- Port to master, master eval with the three-pin trace, lock hash equal to the proven one.
- CHANGELOG, README addendum, stale line reference, worktree cleanup.
- Runbook and todo surfaces: `docs/services/hermes.md`, `docs/agents/shell-devtools.md`, `docs/todo/upstream.md` (two rows ticked), `docs/todo/services.md` (watch row + `[blocked:deploy]` verification row).

## b) Partially done

- **Proof of master itself.** The proof ran on the worktree diff (base `801149772`). Master carries other sessions' changes, its toplevel drv is `r8vnfrcn…`, the proven one `m641grs7…`. My 12 files are byte-equal to the proven ones (`flake.lock` by md5, the rest by diff comparison before the daemon committed, `docs/todo/services.md` expected to differ by other sessions' hunks). A keep-going build of the master toplevel was not run.
- **Lint.** Formatter on the four Nix files only; `shellcheck` not run on `scripts/negative-test-lints.sh` (one-word change) or on the workflow; `nix flake check --no-build` not run on master; the pre-commit hook never saw my files (daemon commits `--no-verify`).
- **TODO gate.** One run, rc=0. No before/after WARN comparison.
- **CI probe.** Fixed and replayed locally; GitHub Actions cannot fetch the private `git+ssh` inputs, so the weekly run will read `blind`, which opens no issue.

## c) Not started

- Deploy, and the post-deploy verification row (hermes version, qmd 2.9.0, cron scope, MCP restart).
- A scripted pre-deploy snapshot of `@home-hermes` and `~/.cache/qmd/index.sqlite*` (owner question 1).
- `docs/agents/nix-flakes.md`: the lesson "a rev-in-URL pin cannot be probed through `nix flake lock --override-input`" is in the hermes runbook, not in the agent guide.
- `hermes-bump.yml`: nothing asks for attention when the probe is `blind` every week, which on this CI is every week.

## d) What I got wrong

1. **I removed `wt-hermes` and `wt-qmd` with `git worktree remove --force` without reading their uncommitted state first.** `wt-final` was diffed against master file by file; the other two were not. `wt-hermes` held the superseded rev-pin form; what `wt-qmd` held uncommitted is not recorded. Probably nothing unported, and that is a guess, not a check.
2. **I wrote a guessed time into the README addendum** ("00:10", "in master since 00:0x") and corrected it to 04:10 / 03:25 only when `date` disagreed. A timestamp is read from the clock, never estimated.
3. **The TODO gate baseline.** I meant to compare WARN counts and ran the gate once.
4. **Nothing is committed under a message of mine.** Every file rode heuristic `chore: auto-commit N changed file(s)` commits, so git history does not say what changed. Amending was not safe: the commits batch other sessions' files.
5. **A wrong first read.** `git diff -- docs/todo/services.md` printed nothing right after the apply and I went on; the daemon had committed the file in between. I confirmed my rows by content afterwards, but at that moment I did not know why the diff was empty.

## e) What to improve

- Worktree removal: `git -C <wt> status --short` and `git diff --stat` in the same command as the removal, and refuse on a non-empty diff unless each file is confirmed ported.
- Port + proof order: build the master toplevel with `--keep-going` before calling a port done when the proof ran on a worktree base that is no longer HEAD.
- Hand-made commit with a real message where the daemon race allows a pathspec commit on files only I touched.
- A `blind` verdict that repeats should open or update an issue, or the probe should say so in its step summary header.
- Document the probe-deafness mechanism in `docs/agents/nix-flakes.md` (pin policy section).

## f) Next (real items from this thread; not padded to 50)

1. Deploy the wave that carries `0f40d677b` (normal wave, not this session).
2. After the deploy: `docs/todo/services.md` `[blocked:deploy]` row "Verify the 2026-12-10 pin updates after the deploy".
3. Before that deploy: keep-going toplevel build of current master in a detached worktree, read the store after.
4. Owner question 1: snapshot of `@home-hermes` and `~/.cache/qmd/index.sqlite*` before the deploy (scripted pre-deploy step or a one-off).
5. Owner question 2: hermes stays on `main` or is held at release revs. Upstream `main` was at `0e8f424dc8` on 2026-12-10; the lock names `770108ef`; the next `nix flake update hermes-agent` by anyone moves it unproven.
6. `docs/todo/services.md` watch row: first CI run of the fixed weekly probe (Monday 05:00 UTC).
7. Decide the `blind` handling of the probe (issue on repeat, or accept).
8. `nix flake check --no-build --all-systems` on master once the host is quiet (darwin eval untouched by my proof).
9. `shellcheck` on `scripts/negative-test-lints.sh` and `hermes-bump.yml` steps; `nix build` of the writeShellApplication wrapper if the script has one.
10. `docs/agents/nix-flakes.md`: add the override-input-vs-rev-pin lesson next to the pin policy.
11. FEATURES rows 128/174 and the AGENTS.md CI cell: re-read once CI has run one fixed probe, then update the ⚠️.
12. Re-run the TODO gate before/after the next queue edit and record the WARN counts in the row.
13. Trash `~/.cache/pin-update/` after the deploy verification row closes (keep `final-proof-2/` until then).
14. `docs/services/qmd` or `shell-devtools.md`: a dated note on where 2.8.3-only consumers lose vector search (the two live MCP processes), to be closed with item 2.
15. After the deploy: confirm the hermes cron scope path and memory cap on the live unit (report 21:38 §1 findings).
16. Unattended-mode check on the live gateway after the deploy (merges/releases/pushes to main refused by default).
17. Default catalog plugin auto-install on first start of the new hermes: verify what it installed on the live host.
18. `nixpkgs-hermes`: re-probe patchelf on unstable at the next pin review (LIFT at ≥ 0.19).
19. `paperless-gpt-src`: re-check upstream tags at the next pin review.
20. If qmd 2.9.0 regresses: rollback is the v2.8.3 tag plus a restore of the pre-migration index (needs item 4).

## g) Questions for the owner

1. Should the deploy take a snapshot of `@home-hermes` and `~/.cache/qmd/index.sqlite*` first, and if so as a scripted pre-deploy step or a one-off command? The qmd 2.9.0 index migration is one way.
2. Does hermes-agent stay floating on `main` (current tree) or do you want it held at release revs? Floating means any later `nix flake update` moves it about 2,000 commits a day without a proof.
3. Do you want the master toplevel built and the deploy fired as soon as the host is quiet, or does the deploy wait for the other open waves (Helium passkeys, vision review) to be merged into one switch?

## Harvest

Items 2 and 6 are existing rows in `docs/todo/services.md` (their `Source:` now also names this report). Items 3 and 4 are pre-deploy steps of item 1, deliberately not queued as separate rows: item 4 waits on question 1, item 3 is what the deploy's own build does. Item 5 waits on question 2. No queue row minted, none closed.
