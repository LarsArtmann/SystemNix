# 2026-12-03 12:05 — Forgejo GitHub retry, round 3: redesigned (offline breaker, no grep, git classification inside the retry) in a HEAD worktree; the FIRST fixture build caught shellcheck SC2329 and 9 listing calls that were never converted; nothing built, committed or deployed; HEAD is undeployable for three foreign reasons

**Scope line.** One continued session run, 2026-12-03 10:45 → 12:05 CET, after the owner's "read, understand, research, reflect; break it down; execute and verify; keep going". Every number below comes from a command that ran in this session. Nothing in the shared tree was edited or committed by this session except this report and the correction note on the 07:25 report. All code is UNCOMMITTED in two worktrees (section b).

**Correction of the 07:25 report (same arc, my claim).** Its §a.1 said the retry's call sites were "the 8 listing GETs; push-mirror's gh_get/gh_code; back-pull's ls-remote and fetch". That was false for the listing GETs: `grep -n 'gh_fetch\|net_retry\|net_git'` on the round-2 file shows call sites only in push-mirror (4 lines) and back-pull (2 lines) and ZERO `gh_fetch` calls. All nine GitHub API listing calls were still bare `curl -s` under errexit. The three fixture legs `mirror-netretry`, `mirror-netexhaust`, `mirror-netanswer` were written against call sites that did not exist. Corrected surface: this report (sections a, d); a pointer note was added under the 07:25 report's scope line.

**Harvest note.** Section f is deliberately NOT harvested into `TODO_LIST.md` / the domain libraries (owner: report, then wait).

## Verdict

| Question                                  | Answer                                                                                                                                                                                                                                                                                                                                                                                     | Evidence                                                                                                                                                                                               |
| ----------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Did the round-2 change build?             | **No.** The first real fixture build of the arc failed in 32 s on shellcheck                                                                                                                                                                                                                                                                                                               | `~/.cache/forgejo-fix/fixture4.log` (10:54:35 → 10:55:07): `Cannot build '…-forgejo-back-pull.drv'`, SC2329 on `net_git()` and `gh_fetch()`; same two findings for `forgejo-push-mirror`               |
| Why not?                                  | `writeShellApplication` runs shellcheck with the optional checks on: a function that is never called (`gh_fetch` in back-pull and push-mirror) or only passed as an argument (`net_git`, called through `net_retry … net_git …`) fails the build                                                                                                                                           | build log lines 25–34 and 38–47; nix stopped after the first failing derivation, so the other five scripts were never graded                                                                           |
| What else was wrong with round 2?         | (1) nine listing calls never converted (above); (2) `net_git` classified with `grep`, and back-pull's `runtimeInputs` has no `gnugrep` (a NixOS unit has none on PATH): `! grep …` would turn a 127 into "final" for a real network error; the fixture cannot see it because the sandbox PATH has grep                                                                                     | `_forgejo-scripts.nix` round 2, line 73; `runtimeInputs = [ curl jq gitMinimal coreutils gawk ]`                                                                                                       |
| What is round 3?                          | `netRetryPrelude` (knobs, `NET_GIT_TRANSIENT`, `net_attempt`, `net_retry` with an offline breaker) + `ghFetchPrelude = netRetryPrelude + gh_fetch`; nine listing calls on `gh_fetch`; push-mirror and back-pull carry the retry prelude alone; back-pull's git calls start with `git`/`timeout N git` so `net_attempt` classifies them (stderr captured to temp files, bash `=~`, no grep) | `~/.cache/forgejo-fix/e1c.py` (anchors asserted: 1 prelude block, 9 listing calls, 6 `text =` lines of which the last two re-pointed, 2 git call sites); `nix-instantiate --parse` green on both files |
| Is round 3 built?                         | **No.** No fixture build, no shellcheck run, no behaviour harness, no negative leg, no formatter                                                                                                                                                                                                                                                                                           | —                                                                                                                                                                                                      |
| Is it committed?                          | **No.** Six files, +531/−148, in `~/.cache/forgejo-fix/wt-head` (detached at `1a5c8e2a3`); shared HEAD has moved 9 commits past that (`b9df0a22c` at 12:05)                                                                                                                                                                                                                                | `git -C ~/.cache/forgejo-fix/wt-head diff --stat`                                                                                                                                                      |
| Is it deployed?                           | **No.** Live is still gen-1039 (`ad2a54592`), boot `9d597963` unchanged since 12-02 14:41                                                                                                                                                                                                                                                                                                  | `readlink /run/current-system`; `/proc/sys/kernel/random/boot_id`                                                                                                                                      |
| Can HEAD be deployed by anyone right now? | **No, for three reasons outside the forgejo files**                                                                                                                                                                                                                                                                                                                                        | two full batteries by others this morning, section c.1                                                                                                                                                 |

## a) Fully done

1. **State re-pinned at session start (10:45).** Shared HEAD `1a5c8e2a3` (now `b9df0a22c`), worktree `~/.cache/deploy-fix/wt` intact at `5b8a87766` (6 files, +470/−130), boot id `9d597963-…` (no reboot since the 07:25 report), `scripts/session-start-probe.sh` rc 0 (log `~/.cache/forgejo-fix/probe-1045.log`): 4 of 9 workflows green (dns-blocklist-drift, hermes-bump, llama-rag-pin-expiry, nixpkgs-compat), 3,580 open rows (2,454 ready), 12 failed units.
2. **Port-compatibility re-checked.** `git diff --stat 5b8a87766..HEAD -- <6 files>`: only `scripts/negative-test-lints.sh` moved (+24 lines, a `storagedirsize` group with no overlap).
3. **HEAD worktree created and the six files ported.** `git worktree add --detach ~/.cache/forgejo-fix/wt-head 1a5c8e2a3`; five files copied; the `gatetimeout` block applied as a patch (`git apply`: hunk #1 succeeded at 1436, offset 24 lines). `bash -n` on both scripts and `nix-instantiate --parse` on the four Nix files: green. Diff +470/−130, identical to the base worktree.
4. **The first fixture build of the whole arc ran** (round 2, in the base worktree): `nix build .#checks.x86_64-linux.forgejo-scripts-fixture --no-link -L` → rc 1 in 32 s. Seven derivations were to be built (avatar-sync, back-pull, fx-wait-wan, push-mirror, mirror-github, reconcile-mirrors, the fixture); back-pull failed the build and nix aborted.
5. **All six scripts read end to end** (mirror-github, reconcile-mirrors, avatar-sync, mirror-starred, push-mirror, back-pull) plus the two units, the sops template that feeds them (`modules/nixos/services/sops.nix:671`: `GITHUB_TOKEN` and `GITHUB_USER` both come from sops, so the scripts' `gh api user` fallbacks never run in production) and the whole fixture (1,050 lines).
6. **Round 3 written and installed** into `wt-head` (`e1c.py`, output parsed, copied):
   - `net_attempt <cmd> …`: one attempt. Every command but git passes straight through. For `git …` and `timeout <n> git …` stderr goes to a temp file and is printed afterwards either way; exit 128 with no transport signature in stderr becomes 22 (final). A `timeout` kill (124) stays a transport failure and is retried.
   - `net_retry <what> <cmd> …`: unchanged contract (0 = answer, 22 = final, 1 = transport failure after `NET_TRIES`), now with an offline breaker: after one call has spent its whole backoff (`NET_DOWN=1`) every later call of the run gets ONE attempt and prints `Error: <what> failed (exit N) — offline since the retry before this one; one attempt, not waiting again`; the first success resets it. Without it a mid-run blackout costs back-pull up to 44 × 75 s, more than its 30-min ceiling.
   - `NET_GIT_TRANSIENT` widened: `Could not connect`, `Connection reset` (curl's text is "Connection reset by peer", which the old list missed), `returned error: 5xx`, `Empty reply`, `Failure when receiving data`, `framing layer`.
   - `gh_fetch` is defined only for the four scripts that list; nine call sites converted (mirror-github 3, reconcile-mirrors 3, avatar-sync 2, mirror-starred 1). avatar-sync's optional `/user` probe keeps its warn-and-count path (`|| response=""`), so an exhausted retry does not kill the run before its summary line and metrics.
   - push-mirror (own `gh_get`/`gh_code`) and back-pull use `netRetryPrelude` alone; back-pull's two call sites lost the `net_git` word.
   - Fixture: leg 10 `bp-breaker` (two repos, `FORGEJO_NET_TRIES=2`, knob 99 → exactly 2 + 1 attempts = 96, both breaker lines asserted).
7. **Deploy history since the 07:25 report read from the logs** (section c.1).

## b) Partially done

1. **Round 3 is written, not proven.** Not built (`fixture5.log` does not exist yet), not shellchecked, not run against the stubs. `nix-instantiate --parse` is syntax only; it passed the round-2 file that could not build.
2. **The HEAD worktree is nine commits behind again** (`1a5c8e2a3` → `b9df0a22c` between 10:45 and 12:05, all daemon commits). The six files must be re-checked for drift before the port.
3. **The old worktree `~/.cache/deploy-fix/wt` still holds round 2** (superseded, +470/−130). It is now a trap: its `_forgejo-scripts.nix` does not build.
4. **Proven in the previous run and still true for the unchanged parts only** (round 2, base worktree): targeted eval of the two gated units rc 0, 2,842 assertions with none failed, `bh.sh` 0 failures, §16 stub harness 8/8, real `--section-16-only` PASS. The retry prelude these harnesses exercised is the one that does not build, so **none of that evidence carries over to round 3**. The `forgejo.nix`, `gate-timeout-audit.nix` and `pre-deploy-check.sh` parts are byte-identical to what was proven.

## c) Not started

- **c.1 HEAD is undeployable, independent of the forgejo files.** Four attempts by others since 07:25; none switched anything:
  - 07:56:50: exit 12 after 1 s (guard trip 2,058 s earlier).
  - 08:35:39: exit 1 after 2,244 s, `148 passed, 70 warnings, 9 failed`: §1 `nix flake check --no-build` red on `checks.x86_64-linux.nix-email-contract` (`error: attribute 'authUsername' missing` at `tests/test-nix-email.nix:177:12`, raised through the upstream stalwart module at nixpkgs `c555305`); §11 seven `vendorHash STALE` (buildflow-67b7f5d, cqrs-bench, erraudit-9e68236, project-discovery-daemon-c72408b, signoz-otel-collector-6627b57, tracking-papers, admin-c72408b) plus `cv-8cba507-go-modules` NOT REALISED.
  - 08:49:58: exit 13 after 41 s (lock held by the 08:35 run).
  - 10:28:48: exit 1 after 2,839 s at 11:16:07, `148 passed, 69 warnings, 10 failed`: the same nine plus a new `nixosConfigurations.evo-x2 evaluation failed` (log line 72; cause not read by this session).
  - A fifth holder was alive at 12:05 (PID 566691).
  - Advisory on both long runs: `VERDICT: MISMATCH` — running nixpkgs `e713fda`, pinned `c555305` (a lock wave floated nixpkgs; "deploy forward or roll the pin back" is undecided). `tests/test-nix-email.nix` was last committed 11-24 (`2655f7281`), so the red check comes from a floated input, not from a recent edit of the test.
  - Consequence for this arc: the same red `nix flake check` runs in the pre-commit hook for any eval-relevant commit, so even a correct forgejo commit cannot land through the hook until `nix-email-contract` is fixed by whoever owns the mail stack.
- c.2 Every proof of round 3 (section f.1–f.7).
- c.3 Commit, toplevel build, flake check, deploy, live verification.
- c.4 Docs and TODO harvest for the whole arc (runbook, CHANGELOG, AGENTS.md lessons, `docs/agents/nix-flakes.md` trap, one TODO close, four mints) — unchanged from the 07:25 report §f.13–f.23.
- c.5 Scratch cleanup (`~/.cache/forgejo-fix/`, both worktrees).

## d) What went wrong (mine)

1. **The previous report overstated E1.** It listed "the 8 listing GETs" as converted. None were. The generator of that run rewrote the prelude but not the call sites, and no grep count backed the claim. The 07:25 report's "Does the retry behave? Yes against stubs" covered the prelude text in isolation, not the scripts that were supposed to use it.
2. **Nothing was built for 3.8 hours of work across two runs.** The fixture is a 32-second build. It would have ended round 2 at once. I sequenced reading, harnesses and evals in front of the cheapest real gate.
3. **Round 2 could not have deployed.** SC2329 fails `forgejo-back-pull` and `forgejo-push-mirror` at build time, so a toplevel build would have died on them after the §11 FODs.
4. **Round 2 carried a latent false "final".** `net_git`'s `grep` does not exist in the back-pull unit; the first real DNS burst would have been classified "final" and the retry would never have run in production. Found by reading, not by any gate.
5. **A shared prelude was prepended to six scripts regardless of what each calls.** Three scripts defined functions they never use.
6. **I built in the stale base worktree first**, then decided all proofs belong at HEAD. One wasted cycle (32 s), but the wrong order.
7. **The tracker was not updated for 80 minutes** (the list still says "re-establishing state"). Same failure as the previous run's d.2.
8. **The retry span is still a guess.** I planned to measure burst lengths from the captured dnsblockd journal (`~/.cache/forgejo-fix/dns-boot0.txt`) and did not; `NET_TRIES=5` with 5 → 10 → 20 → 40 s (75 s span) stands on the one 78-second burst in the 07:25 report.
9. **I planned around the pre-commit hook without reading it.** I learned from a deploy log, not from the hook, that a red tree check blocks every eval-relevant commit.

## e) What we should improve

1. **Build first.** For a change to a `writeShellApplication` script the cheapest real gate is `nix build` of the script derivation (seconds, runs shellcheck). Parse checks, extracted-text harnesses and consumer evals come after it, never instead.
2. **`writeShellApplication` fails on optional shellcheck checks** (SC2329 "function is never invoked", class info). Rules: a function must be called as a command word, never only passed as an argument; a shared prelude must be split so that every script defines only what it calls. Lesson for `AGENTS.md`.
3. **A prelude must be self-sufficient.** It may use only what every wrapper has (bash, coreutils). `grep`, `awk`, `timeout` need a `runtimeInputs` entry per script; the fixture sandbox hides the difference because its PATH carries them.
4. **"Converted" needs a count.** A claim that call sites were rewritten ships with the grep count in the same line (`9` here), and the handover summary carries that count, not the intention.
5. **Harnesses that extract code by name go stale** (`bh.sh` keys on `ghFetchPrelude`, which no longer exists as the retry part). Prefer the committed fixture; keep extracted-text harnesses as throwaways and say so.
6. **The deploy path has three foreign gates right now** (red `nix flake check` from a floated stalwart schema, eight stale or unrealised go-modules FODs after the nixpkgs float, nixpkgs running ≠ pinned). Every session on this box is paying for them; one owner for each would end the whack-a-mole.
7. **Handover summaries must carry the grep-proven fact, not the plan.** This session lost its first hour to a summary sentence that described an intention as a result.

## f) Next (ordered; none harvested)

1. In `~/.cache/forgejo-fix/wt-head`, pressure read first: `nix build .#checks.x86_64-linux.forgejo-scripts-fixture --no-link -L > ~/.cache/forgejo-fix/fixture5.log 2>&1`; fix what shellcheck or the stubs find, regenerate through `e1c.py` (never hand-edit past its anchors), rebuild until all seven derivations and the fixture pass.
2. Confirm in bash that `VAR=x func` exports `VAR` to the children `func` starts (the fixture's `FORGEJO_NET_TRIES=2 run "$PUSH"` legs depend on it; the older shadow legs use the same form).
3. Measure the DNS bursts from `~/.cache/forgejo-fix/dns-boot0.txt` (cluster `forwarder query failed` lines, list the ten longest) and set `NET_TRIES`/`NET_BACKOFF` so the span covers the longest normal burst with margin; record the numbers in the runbook.
4. `CASES=gatetimeout bash scripts/negative-test-lints.sh` (3 full evals; expect `wan-floor` PASS, `dns-floor` PASS, `comment-control` PASS).
5. `nix fmt -- <6 files> --fail-on-change` at HEAD's formatter; `git status` for unrelated rewrites; re-parse.
6. Re-point the worktree at the current HEAD (`git -C wt-head switch --detach <rev>` keeps the six modified files): re-run the drift check `git diff --stat 1a5c8e2a3..<rev> -- <6 files>`; re-apply the `gatetimeout` block if the harness file moved again.
7. Targeted eval at that tree: both gated units render the `-wait-wan` ExecStartPre, `TimeoutStartSec` 2h / 30min, failed-assertions count 0 (`~/.cache/forgejo-fix/units2.nix`).
8. Commit in the worktree so the pre-commit hook runs on exactly these six files; its `nix flake check --no-build --all-systems` run is the flake-check proof. Blocked while `nix-email-contract` is red (question 1).
9. Frozen worktree at the commit: `nix build .#nixosConfigurations.evo-x2.config.system.build.toplevel --no-link --keep-going`; prove by `nix-store -q --deriver`, never by rc.
10. Land on master (`git -C <shared> merge --ff-only <commit>`; rebase onto the new tip if it moved), never `--no-verify`.
11. Deploy per the ruling on question 1 via `scripts/deploy-when-quiescent.sh --fire`; never forced. Verify profile AND boot-entry anchors.
12. Live verify: `journalctl -u forgejo-github-sync` shows `forgejo-github-sync: GitHub reachable (HTTP 200…` before the first listing, back-pull's gate line likewise, both runs green; within 24 h one `retry 1/4` line followed by a green run.
13. Fixture leg for the breaker's reset (a success after an exhausted call restores the full backoff for the next call).
14. Fixture leg for a `timeout`-killed git call (exit 124 must be retried, never final).
15. Decide the reconcile stale-probe: `gh api` exits 1 for a 404 and for a transport blip alike, so a blip still files a live repo as "upstream deleted" for one report-only run; `curl -f` under `net_retry` separates them (22 = final).
16. `forgejo-mirror-starred`: its listing has no array guard (phantom-green class); add the guard or delete the script if it is dead (manual-only, no unit).
17. Runbook `docs/services/forgejo.md`: sync-model rows (push-mirror phase 5, back-pull 10 min, lock-clean 1 h), "Both directions", "GitHub transport: start gate + in-script retry + offline breaker", "Stale commit-graph locks are cleaned hourly"; replace the stale `commit-graph.lock` bullet.
18. `CHANGELOG.md`: one entry for the 2026-12-02/03 forgejo arc (none exists).
19. `AGENTS.md` lessons: build first for `writeShellApplication` scripts (e.2); a prelude is self-sufficient or broken (e.3); a probe skips only on an evaluated value (07:25 e.1); consumer eval before harnesses, `builtins.length (map …)` does not force (07:25 e.2).
20. `docs/agents/nix-flakes.md` trap: `builtins.getFlake "path:."` is refused on nix 2.35.6 even with `--impure`.
21. TODO close: auto-deduplicate commit-graph lock row (`TODO_LIST.md:578` + `docs/todo/services.md:185`).
22. TODO mint `[ready]`: dnsblockd resilience to DoT forwarder dial bursts (dial timeout / serve-stale / second path), evidence on `docs/todo/monitoring.md:450`.
23. TODO mint `[ready]`: gate-timeout audit floor derived from the gate script's budget; discordsync's `-wait-dns` clone runs a 300 s budget against the 4-min class floor.
24. TODO mint `[ready]`: the sops-nix templates assertion whose message cannot evaluate (07:25 report e.5).
25. TODO mint `[decision]` (library only): `lars/nixpkgs` mirror (question 2).
26. `mkWanGate` returns `TimeoutStartSec = lib.mkDefault "18min"` like `mkDnsGate`; move it to `lib/default.nix` when a second consumer exists.
27. `forgejo_back_pull_*` and `forgejo_push_mirror_missing` textfile metrics + Gatus checks.
28. Start back-pull from `deploy.sh` post-switch like the sync (`--no-block`).
29. Verify from the Forgejo v15 source whether push mirrors force-push; fix the code comment that cites a TODO row.
30. Bound back-pull per-call latency (88 HTTPS handshakes took 5 min 42 s under load): one `ls-remote` per repo against a batched API listing.
31. `Persistent=` + `RandomizedDelaySec` on the back-pull timer so it never lands on the sync's second.
32. Turn the §16 stub harness into `scripts/test-pre-deploy-s16.sh` so "probe failed ≠ skip" has a committed negative leg.
33. Fixture leg for the multi-gate "strictest floor" branch of the audit (a unit with `-wait-dns` and `-wait-wan`).
34. Scope the `VERDICT: MISMATCH` advisory to full-battery runs (it prints inside `--section-16-only`).
35. `docs/services/dnsblockd.md`: document the burst class and the two client-side mitigations (gate, retry).
36. Post-deploy smoke addition: `systemctl show -p ExecStartPre forgejo-github-sync` must contain `-wait-wan`.
37. Trash `~/.cache/deploy-fix/wt` (round 2, superseded, does not build) and, after the port, `~/.cache/forgejo-fix/` + `wt-head`.
38. Foreign blocker, whoever owns the mail stack: `checks.x86_64-linux.nix-email-contract` — `relay.authUsername` is gone from the rendered `MtaRoute` object; eval the object's keys at the floated stalwart input and decide whether the test or the module is wrong (a missing relay login would be a live break of the Resend relay, not only a red check).
39. Foreign blocker: the seven stale + one unrealised go-modules FODs (`scripts/fod-hash-diff.sh /var/log/systemnix-deploys/2026-12-03_10-28-48.log --apply`), and the ruling whether the pinned nixpkgs `c555305` or the running `e713fda` graph is canonical.
40. Foreign: read `/var/log/systemnix-deploys/2026-12-03_10-28-48.log` line 72 (`nixosConfigurations.evo-x2 evaluation failed`) and classify it (tree churn rc 102 or a real eval error).
41. Re-run `scripts/crash-triage.sh --boots 6` and confirm the ledger row for freeze #68 (carried).
42. Confirm §15 has the freeze #68 evidence file before the next deploy (carried; sibling report owes it).
43. Confirm the `2026-12-02_12-58` report's "fixed in tree" items rode gen-1039 (carried).
44. Close `docs/todo/services.md:202` (forgejo-mirror-health persistence bar; deployed with gen-1039; needs the live textfile read) (carried).
45. Check google-sync and hermes-bump journals for the same exit 6/35 pattern; extend gate + retry only if they show it (carried).
46. Update this report's successor sections a–c once round 3 is built, committed and deployed.

## g) Questions (cannot be resolved from the tree)

1. **May I repair the three foreign deploy blockers myself, or stop at the six forgejo files?** They block both the pre-commit hook and every deploy: the red `nix-email-contract` check (a floated stalwart schema; mail stack), the seven stale + one unrealised go-modules FODs, and the nixpkgs running ≠ pinned question. Repairing them means editing surfaces other sessions own; not repairing them means the forgejo fix stays in a worktree. My default if unanswered: I do not touch them and report them as blocked.
2. **`lars/nixpkgs`** (unchanged): its mirror is still `mirror=true, empty=true` and quarantined. Skip-list it, or raise `[git.timeout] MIGRATE` and re-migrate once (a multi-gigabyte clone on a box at io PSI 70 %)? My default: skip-list, decision recorded.
3. **"Sync in both directions"** (unchanged): today 484 pull mirrors stay one-way (GitHub → Forgejo) and only the native repos with a GitHub push mirror are two-way (push-mirror + back-pull). Is that the intended scope, or should named pull mirrors be flipped native (which ones)? My default: current scope, recorded as the runbook's "Both directions" section.
