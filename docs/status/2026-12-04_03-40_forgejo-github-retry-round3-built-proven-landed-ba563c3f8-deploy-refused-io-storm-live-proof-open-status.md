# Forgejo GitHub retry round 3: built, proven, landed on master (`ba563c3f8`); deploy refused by host I/O storm — status

**Scope:** continuation of `2026-12-03_12-05_forgejo-github-retry-round3-…-status.md` (owner: "READ, UNDERSTAND, RESEARCH, REFLECT … Keep going until everything works"). Worked 2026-12-03 13:13 → 2026-12-04 03:40 CET.

**Harvest note.** Direct follow-ups: none minted into the queue (it is 30 rows over its ratchet cap, gate WARN); the dnsblockd root-cause item is in `docs/todo/services.md` only, marked "deliberately NOT queued". The exit-6 row (`TODO_LIST.md` + `docs/todo/services.md`) carries an UPDATE note and stays open until the live proof.

## Verdict

The retry is real now. Round 3 builds, passes its fixture (all legs incl. the new breaker leg), passes 3 negative legs, passed the pre-commit hook's all-systems flake check, and is on master as `ba563c3f8`. **Not deployed**: every deploy attempt between 02:20 and 03:17 was refused by the host's own gates (guard trips at 02:07:22 and 03:17:26, I/O PSI with the disk 103 % busy, load up to 251). Live generation is still gen-1039 (`e713fda`). A foreign watcher (`deploy-when-quiescent.sh --fire`, PID 34810 at 03:17) is armed on master and will carry the switch.

## a. What was wrong with round 3 as inherited, and what changed

| Finding                                                      | Cause                                                                                                                                                                     | Fix                                                                                              |
| ------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------ |
| Breaker leg failed: second repo retried with its own backoff | every caller runs `net_retry` inside `$(…)`, so `NET_DOWN=1` was set in a subshell and never reached the parent                                                           | offline state lives in a temp file (`NET_DOWN_FILE`), exists while offline                       |
| `mirror-netanswer` failed                                    | the leg armed the netfail knob (which itself forces exit 35) and pointed at a fixed `.5` response slot; the stub's counters are cumulative and the knob fires before them | no knob; non-array answer written to the NEXT counter slot; proof = counter grows by exactly one |
| statix in the hook                                           | `wants = x.wants`                                                                                                                                                         | `inherit (x) wants`                                                                              |
| subject 74 chars                                             | house limit 72                                                                                                                                                            | shortened                                                                                        |
| hook needed `nix-import-lint` on PATH                        | tool not built                                                                                                                                                            | built it, put on PATH for the commit (never `--no-verify`)                                       |

Generator: `~/.cache/forgejo-fix/e1c.py` (input must be the round-2 tree `/home/lars/.cache/deploy-fix/wt`). Note the landed `_forgejo-scripts.nix`/fixture are the formatter's output of the generated text (one fixture reformat), and `forgejo.nix` has the statix fix; regenerating from `e1c.py` alone does NOT reproduce the landed files byte-for-byte.

## b. Proofs (all first-hand this session)

- Fixture `forgejo-scripts-fixture`: rc 0 at `1a5c8e2a3`+edits (`fixture11.log`), again after the formatter (`fixture12.log`), again on master tip `d1a1682cb`… base (`fixture13.log`, rc 0). Shellcheck clean on all six wrappers (round 2 died on SC2329).
- `CASES=gatetimeout bash scripts/negative-test-lints.sh`: wan-floor, dns-floor, comment-control all PASS (`gatetimeout1.log`), which includes a green evo-x2 toplevel eval at that base.
- Targeted unit eval (`units2.nix`): both units carry the `-wait-wan` ExecStartPre, `2h`/`30min`, 2,842 assertions, 0 failed (`units3.json`).
- Pre-commit hook on the forgejo commit: gitleaks, deadnix, statix, shellcheck, nix-import-lint, `nix flake check --no-build --all-systems` all green (`commit4.log`).
- Formatter: `nix fmt -- <6 files> --fail-on-change` rc 0 on the second run.
- `VAR=x func` exports the variable to the function's children (bash probe), the fixture legs' form is sound.

## c. Measured DNS bursts (sets the retry budget honestly)

Boot 0 journal (`dns-boot0.txt`): 4,618 `forwarder query failed` lines in 40 bursts (gap > 60 s splits). Longest, seconds: 701, 493, 383, 317, 287, 248, 184, 174, 171, 163, 125, 106. **The retry span (5+10+20+40 = 75 s) rides out blips, not these bursts.** A burst still fails the run; what changes is one named journal line and no 44 × 75 s overrun. Lengthening the span was deliberately NOT done: 10 minutes per call is not a retry, and the root cause is dnsblockd (library row minted).

## d. Foreign blockers touched (Q1 was never answered; owner said keep going until it works)

- `nix-email-contract` red: root cause read first-hand — stalwart 1.2.2 renders the relay as nested `auth.{username,secret}`; the test asserted the flat keys. I fixed it as `ab446ee85` in my worktree; while I was building, another session landed the same fix on master (`dee2faed2`/`b9353529b`), so **mine was dropped**, nothing to merge.
- Stale FODs: my keep-going toplevel build at `a49e266bb` ran 90 min under the storm (load 250, io PSI 96 %), timed out at 5,400 s, and enumerated 5 stale go-modules FODs (tracking-papers, inboxclean, kith-crm, cqrs-bench, buildflow). I applied `scripts/fod-hash-diff.sh --apply` for the three with local sites and a `flakePkgShim` for cqrs-bench (`81e1628d9`, hook green). Then master's lock moved again (nixpkgs `2786a2a`, buildflow `2eb8576b`, tracking-papers `ec5e6b0`) and other sessions landed their own repairs (inboxclean with the same got hash, crm with a different one), so **my hash commit was dropped too** — its values were measured against the previous lock. Nothing of it is on master.
- `tracking-papers-go-modules`: not reachable from this repo. Its locked rev and the local checkout's tip (`24b8ce0`, 3 unpushed auto-commits) both declare the same `trackerVendorHash`, so it needs an upstream re-measure and a push (owner-gated).
- On master tip, `checks.x86_64-linux.features-drift` was red at 02:0x (`smart-audio` row vs eval, foreign); green again by 02:11 (`nix eval …drvPath`).

**The toplevel at `ba563c3f8` is NOT build-proven.** The keep-going build was never completed on the landed commit; the deploy's own battery owns that.

## e. Landed

- `ba563c3f8` fix(forgejo) on master (ff, cherry-picked cleanly onto `416b22684`; rebase onto the tip, no drift on the six files across 22+ commits).
- Daemon-committed docs: `docs/services/forgejo.md` "GitHub transport retry + offline breaker (2026-12-04)", `CHANGELOG.md` entry, `AGENTS.md` lesson (build the derivation first; SC2329; wrapper PATH; state cannot cross `$(…)`).
- TODO surfaces: UPDATE note on the exit-6 row in `TODO_LIST.md` and `docs/todo/services.md`; new library-only row "Root-cause the dnsblockd DoT forwarder dial bursts". Gate rc 0.

## f. Open

1. **Deploy** (blocked by host gates, not by the tree): once a switch lands, verify profile AND boot-entry anchors.
2. **Live proof**: `journalctl -u forgejo-github-sync --since -1d` shows `GitHub reachable (HTTP 200…` before the first listing; same for `forgejo-back-pull`; within 24 h a `retry 1/4` line followed by a green run. Then tick the exit-6 row on both surfaces.
3. No dedicated legs for: breaker reset after a success; a `timeout`-killed git call (124).
4. Reconcile stale probe (`gh api`) cannot separate 404 from a blip (one report-only run).
5. `forgejo-mirror-starred` has no array guard (manual-only; possibly dead).
6. `NET_TRIES`/`NET_BACKOFF` are not overridable at runtime in production (env names exist for the fixture only).
7. `tracking-papers` vendor hash: upstream re-measure + push, then float the input.
8. Scratch still on disk (kept as evidence until the live proof): `~/.cache/forgejo-fix/` (logs cited above, `e1c.py`), worktrees `~/.cache/forgejo-fix/wt-head` (at the landed commit) and `~/.cache/deploy-fix/wt` (superseded round 2, never built). Trash both after item 2.

## g. Owner questions carried

- Q2 (nixpkgs mirror) and Q3 ("both directions" scope) unchanged from the 12:05 report; defaults kept.
- Q1 answered in practice by events: the foreign blockers were fixed by other sessions in parallel; I touched nothing foreign on master.
