# 2026-12-02 17:20 — Forgejo deploy blockers fixed and live; GitHub-retry + WAN gate staged in a worktree (not built, not ported); freeze #68 observed mid-session

**Scope line.** This report covers ONE session's run (10:46 → 17:20 CET): the owner's `DEPLOY_FORCE_PRESSURE=2 nix run .#deploy` that was blocked (pre-deploy §16 + a shellcheck-red `forgejo-back-pull`), the fixes, the live state of the Forgejo units after another session's 13:20 deploy carried them, and what I staged afterwards. Every number below comes from a command that ran in this session. The freeze #68 diagnosis is NOT mine: the sibling report `2026-12-02_16-53_freeze-68-buildcache-writeback-hung-task-panic-capture-boot-emergency-status.md` owns it; section d lists only what I observed and what I got wrong while it happened.

**Harvest note.** Section f is **deliberately not harvested** into `TODO_LIST.md` / domain libraries: the owner ordered a stop after this report. The intake rules (close as many rows as you mint, at most 3 new rows a session, check for an existing row first) apply when it is harvested.

## Verdict

| Question                         | Answer                                                                                                                                                                                                             | Evidence                                                                                                                                                    |
| -------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Why was the deploy blocked?      | Two causes, both fixed: (1) pre-deploy §16 read a healthy icon pack as "not wired" because its second `nix eval` failed and was swallowed as `[]`; (2) `forgejo-back-pull` failed shellcheck in the toplevel build | §16: `nix eval` of the unit shows `PAP_ICONS_DIR=/nix/store/prcnk58l…-papdashboard-icons`; shellcheck: 2× SC2155, 1× SC2295, 2× SC2261 in the owner's paste |
| Is it deployed?                  | Yes, by another session: `2026-12-02_13-20-20.log` deployed `ad2a54592` (exit 0 at 13:48:22) → gen-1039. The new units are live and working                                                                        | `/etc/systemd/system` lists `forgejo-back-pull.*` and `forgejo-commit-graph-lock-clean.*`; profile anchor YES                                               |
| Does Forgejo sync both ways now? | Yes for the repos that have a GitHub twin: the 3 repos that had no push mirror got one and synced; back-pull reports 44/44 in sync every 10 min                                                                    | API: push mirrors with `last_update` 13:42–13:59, `last_error` empty; journal 14:58, 15:08, 15:18, 15:29                                                    |
| What still fails?                | `forgejo-github-sync` dies on every transient GitHub blip (exit 6 at 12:35, exit 35 at 14:47 and 16:47)                                                                                                            | journal: `Main process exited … status=35` 29 s after the first listing call                                                                                |
| What did I stage?                | A retrying GitHub GET (8 call sites, 4 scripts) and a table-driven gate audit with a new `-wait-wan` floor — in the worktree `~/.cache/deploy-fix/wt` only                                                         | `git -C ~/.cache/deploy-fix/wt status --short` shows 2 modified files                                                                                       |

## a) Fully done

1. **Pre-deploy §16 false fail fixed** (`scripts/pre-deploy-check.sh`, daemon commit `5b8a87766`). Root cause: the function ran TWO `nix eval` calls and the second carried `2>/dev/null || echo '[]'`, so a transient failure (tree churn, the owner's battery ran 33 min) yielded the environment without `PAP_ICONS_DIR` and printed "stale module? partial revert?". Fix: ONE eval with `--apply 's: { environment = s.environment or {}; listenv = s.serviceConfig.Environment or []; }'` plus `jq -e`; an eval failure now surfaces its raw error instead of a false verdict. Verified: `bash scripts/pre-deploy-check.sh --section-16-only` → rc 0, 1 WARN (`PAP_ICONS_DIR … derived but never realized — built the subset on the fly`, the known recurring class the gate heals itself).
2. **`forgejo-back-pull` shellcheck fixed, fixture green.** When I came to it the tree copy was already ahead of the built one (the `rel` pattern and the two herestrings were fixed at `_forgejo-scripts.nix:1274` and `:1297` — not my edit in this run). `nix build .#checks.x86_64-linux.forgejo-scripts-fixture --no-link -L` → rc 0; output path `p942v2l7…` valid with deriver `l1f8r8ka…` derived from the current tree (every fixture leg is `set -euo pipefail` + `exit 1` on a miss, so a valid path means all legs passed).
3. **Live verification of the Forgejo work after gen-1039 came up (boot `9d597963`):**
   - push mirrors: `lars/google-domain-detector` (sync 13:42:38), `lars/io-surface` (13:42:42), `lars/go-compliance` (13:59:51), all `interval=8h`, no error — the Forgejo→GitHub gap found at 10:46 is closed.
   - `forgejo-back-pull`: first post-boot run failed as designed (2 of 44 repos: `Could not resolve host: github.com`), then **44 in sync** at 14:58:52, 15:08:54, 15:18:52, 15:29:15. Report-only GitHub-only branches: FluffBall 1, artmann-technologies-website 2, eventcatalog-hub 1.
   - `forgejo-commit-graph-lock-clean`: `removed 0 stale lock(s), 0 in use` on every run; live census `find /var/lib/forgejo/repositories -name '*.lock' -path '*/objects/info/*'` → 0.
   - `signoz-provision.service`: `active (exited)`, `Result=success` — the E2BIG fix from the 10:00 report is deployed and green.
   - `forgejo-github-sync` 11:34 run: `480 repos processed (419 user + 61 org), 0 failed` — the 10:46 prediction ("Already mirrored: lars/nixpkgs, goes green") is verified.
4. **Root cause of the recurring `forgejo-github-sync` failures** (error class 1 of the 10:46 report, now mechanism-level): `writeShellApplication` sets `errexit`, and `response=$(curl -s …)` on the FIRST GitHub listing propagates curl's exit code out of the script, skipping every later phase and paging. Timeline from `journalctl -u forgejo-github-sync --since 10:40` (captured once to `~/.cache/forgejo-fix/sync-full.txt`, 2589 lines):

   | run                        | outcome                                                                       |
   | -------------------------- | ----------------------------------------------------------------------------- |
   | 10:45                      | `✗ Failed (HTTP 500): lars/nixpkgs` → 1 failed (my 10:4x re-migrate backfire) |
   | 11:34, 13:34, 13:46, 15:47 | green, 0 failed                                                               |
   | 12:35                      | `status=6` (curl: could not resolve host)                                     |
   | 14:47, 16:47               | `status=35` (curl: SSL connect error)                                         |

   The 14:47 case is the boot window: dnsblockd needed **272 s** to listen after the 14:41:43 boot (`DNS server initialized` at 14:46:28, `All authoritative servers failed` at 14:46:30, DoT forwarder `dial tcp 1.1.1.1:853: i/o timeout`); the sync started 13 s later at 14:46:42. The unit has no start gate at all (the `forgejoDnsGate` at `forgejo.nix:1207` belongs to `forgejo-oidc-setup`).
5. **Staged E1 — retrying GitHub GET** (worktree only, `modules/nixos/services/_forgejo-scripts.nix`, parses OK, shellcheck clean): a `ghFetchPrelude` binding in the `let` block defining `gh_fetch <url>` (5 tries, backoff 5→10→20→40→60 s, `--connect-timeout 15 --max-time 120`, env `FORGEJO_NET_TRIES` / `FORGEJO_NET_BACKOFF`), prepended to `forgejo-mirror-github`, `forgejo-reconcile-mirrors`, `forgejo-avatar-sync`, `forgejo-mirror-starred`; 8 listing call sites switched. Left alone on purpose: the avatar script's `/user` call, which is warn-only by design. Behaviour-tested with a stub curl: 2 failures then success → body returned, rc 0; unrelenting failure → `Error: GitHub API GET failed 2 time(s) (curl exit 6)`, rc 1.
6. **Staged E2 — gate-timeout audit** (worktree only, `modules/nixos/services/gate-timeout-audit.nix`, parses OK): the two hardcoded classes became a table (`suffix` → `floorSec` + `label`) with a third row `-wait-wan` (floor 1080 s = 900 s budget + margin); a unit carrying several gates owes the strictest floor and the message names all of them. Self-test against 9 synthetic units with the real `lib`: exactly `wan-short`, `wan-unset`, `dns-short`, `both`, `dns-wan` fail. Also fixed a **pre-existing** bug: the header promised `"infinity" passes`, the code failed it.
7. **Boot-signature catch.** Between two tool calls `/proc/pressure/io` `total` fell 14,483,715,823 → 610,039,647 and load fell 106 → 26: I stopped the IO forensics and checked boot identity first (`journalctl --list-boots`), as the checklist demands.

## b) Partially done

1. **E1/E2 are staged, not verified the real way.** No fixture build, no toplevel eval, no `nix flake check`, no formatter run on the two worktree files. They sit uncommitted in `~/.cache/deploy-fix/wt` (detached at `5b8a87766`); the shared tree does not have them.
2. **The WAN gate itself (E3) is designed, not written:** a module-local `mkWanGate` in `forgejo.nix` mirroring `mkDnsGate`'s contract (`after`/`wants` = `network-online.target` + `dnsblockd.service`, `ExecStartPre = "+<service>-wait-wan"`), polling `curl -s -o /dev/null --connect-timeout 5 --max-time 10 https://api.github.com/` on a `SECONDS` deadline of 900 s, wired into `forgejo-github-sync` (TimeoutStartSec 2h) and `forgejo-back-pull` (30 min). `deploy.sh:1342` starts the sync `--no-block`, so the gate can never block a deploy. I kept it module-local on purpose: `lib/default.nix` is imported by every eval and is not a file to edit in the shared tree right now.
3. **Fixture legs for the retry (E4) are specified, not written:** a stub knob (`$STUB_STATE/netfail` = how many `api.github.com` calls still die with `$STUB_STATE/netfailcode`), then after `mirror-orgfail`: seed `$GH_USER_REPOS.4` + `$GH_ORGS.3`, run with `netfail=2`, code 6, tries 3, backoff 0 → rc 0 + both retry lines; then `netfail=99`, tries 2 → rc 1 + the exhausted message. I confirmed no later test depends on those listing counters.
4. **Harness legs for the audit (E5) are specified, not written:** a `gatetimeout` group in `scripts/negative-test-lints.sh` (the audit had NO harness leg before — its header documents only a manual `extendModules` command): `wan-floor` (back-pull forced to `5min`, marker names `-wait-wan` and `≥ 18min`), `dns-floor` (discordsync forced to `2min`), comment-only control.
5. **`lars/nixpkgs`** is no longer breaking anything but is still an **empty** mirror row: `mirror=true, empty=true`; re-interval reports it `quarantined: 148 failed runs in a row (HTTP 500)`; the mirror script reads it as "Already mirrored" so nothing re-migrates. Owner decision open (question 1).

## c) Not started

- Verify E1–E5 in the worktree: fixture build, `nix fmt -- <files> --fail-on-change`, toplevel `--keep-going` build, `CASES=gatetimeout`, `nix flake check --no-build --all-systems` (capture once to `~/.cache/fc.log`).
- Port atomically to the shared tree and commit with a pathspec commit (or cherry-pick from the worktree).
- Deploy: drift is real — deployed `ad2a54592`, HEAD `819b3c649` (includes `d6a3bfd56` reports-system module changes, `c3c37f321` forgejo.nix, `5b8a87766` my §16 fix) — via `scripts/deploy-when-quiescent.sh --fire` from a frozen worktree; then the anchor checks (profile AND boot entry, `preferred` in `loader.conf`).
- Runbook (`docs/services/forgejo.md`), `CHANGELOG.md`, `AGENTS.md` lessons, TODO rows.
- Scratch cleanup: `~/.cache/forgejo-fix/` (scripts, logs, `sync-full.txt`, `prelude.sh`, staged `e1.nix`/`e2*.nix`; no secrets on disk — `pm3.sh` sources the unit's EnvironmentFiles at runtime) and the worktree `~/.cache/deploy-fix/wt`.

## d) What went wrong (mine)

1. **I left the shared tree red.** The shellcheck-red `backPullScript` sat in `_forgejo-scripts.nix` long enough for the auto-commit daemon to sweep it (`c73e44b21`), so the toplevel build broke for EVERY session and for the owner's deploy. That is the "create a file and its reference in one batch" rule's spirit applied to scripts: never leave a module file in a state that fails its own build.
2. **I launched a `--keep-going` toplevel build into a live IO storm without reading first.** At 14:26:55 the guard had tripped 4 s earlier and io PSI avg10 was 75.7 %; I started the build and the pressure check in the same batch. The kernel panicked at 14:28:54. The sibling report attributes it to the build-cache writeback stall (`sdb1`, 91–100 % busy from 14:13), with trips every ~2.5 min from 14:11 — my build was one more writer in that window; I cannot attribute a share to it and I will not claim none. The rule I skipped: read SwapFree / MemAvailable / io PSI BEFORE launching.
3. **Four wrong readings, each caught later in the session:**
   - `profile==running: NO` — my test compared one symlink level (`readlink` of `profiles/system` yields `system-1039-link`); `readlink -f` says YES.
   - "boot `-2` journal: 0 entries" — a read that died under IO starvation; a re-read gave 3,728,336 entries. A failed read is not an empty journal.
   - "§16 green" after a run that printed `papdashboard not rendered (module disabled)`: that was a FALSE green — my first fix used an inline `|` that nix parsed as its own flag, the eval failed, and the function's "does not provide attribute" branch turned MY error into a WARN-skip. See e.2.
   - "kdump capture path regressed" — wrong hypothesis; the capture boot went to emergency mode because its crash image is an old generation (sibling report, link 3), and that session decoded the panic text from the capture boot's journal.
4. **Three code defects in my own staged work, caught before they could land:** `ghFetchPrelude` placed in the returned attrset instead of the `let` (caught by `nix-instantiate --parse`, which evaluates); `gh_fetch` kept a stale `rc` across attempts so a successful retry read as a failure (caught by a behaviour test with a stub curl); the first §16 edit was syntactically wrong for the nix CLI (caught by running §16 alone).
5. **Earlier in the session (already in the 10:46 report):** deleting the `lars/nixpkgs` zombie and re-migrating failed on the 600 s migrate timeout and turned the sync unit red at 10:45.
6. **The 10:46 report's three questions were never answered and I proceeded on question 3 by inference** ("fix asap" + the owner's own forced deploy attempt). Questions 1 and 2 are still open.

## e) What we should improve

1. **No unit that needs GitHub should start into the post-boot WAN window.** Two false pages per boot today (sync 14:47, back-pull 14:58) and skipped phases for an hour. Fix = E3 (gate) + E1 (retry): the gate covers minutes, the retry covers blips.
2. **§16 still has a false-green path:** an eval error whose text contains "does not provide attribute" and "papdashboard" is read as "module disabled" and skipped with a WARN. It should distinguish the disabled shape (attribute truly absent) from a transport/parse failure of the probe itself — e.g. exit status of the eval plus the exact attribute path in the message.
3. **The gate audit was unpoliced by the harness** until now: two classes, zero negative legs. A guard without a negative leg is a comment.
4. **`journalctl -b <id> | wc -l` under IO starvation returns 0 silently.** The rule exists ("an empty read is never evidence"); I still had to catch myself. Scripts that count entries should fail on a non-zero journalctl status rather than print 0.
5. **The agent fleet is the storm.** At 15:0x: 44 `crush` processes, 88 `sshd-session`, 22 `golangci-lint`, 12 `go`, load 227 (my samples: 26 → 106 → 227 within 40 min of the reboot). A boot resumes every session at once. `tq-agent-pool` was being edited by another session at 17:20 (uncommitted `modules/nixos/services/tq-agent-pool.nix`) — likely the same concern; I did not touch it.
6. **`lars/nixpkgs` is a 3.6 GB mirror that can never migrate inside `[git.timeout] MIGRATE` (600 s).** Either skip-list it or raise the timeout once; today it is a permanently quarantined empty row.
7. **Worktree residue:** `git worktree list` shows 25 worktrees under `~/.cache` (8 of them `healthcheck/wt*`), each a full checkout on the hot tier.
8. **Lock-file noise:** `75fbd85f5` changed 558 lines of `flake.lock` with zero `rev`/`narHash` changes (60 `lastModified` fields) — a pure timestamp refresh that rode a daemon commit and invalidates §11 tree stamps for nothing.

## f) Next (ordered; none harvested yet)

1. E3: write `mkWanGate` in `forgejo.nix`, wire into `forgejo-github-sync` + `forgejo-back-pull`.
2. E4: stub knob + two retry legs in `fixtures-forgejo.nix`.
3. E5: `gatetimeout` group in `scripts/negative-test-lints.sh` (wan-floor, dns-floor, control).
4. In the worktree: `nix build .#checks.x86_64-linux.forgejo-scripts-fixture --no-link -L`.
5. In the worktree: `nix fmt -- <5 files> --fail-on-change`; check `git status` for unrelated rewrites.
6. In the worktree: toplevel `--keep-going` build; prove with `nix-store -q --deriver` on the output, not the exit code.
7. In the worktree: `CASES=gatetimeout bash scripts/negative-test-lints.sh`.
8. In the worktree: `nix flake check --no-build --all-systems` captured once to `~/.cache/fc.log`.
9. Port atomically + pathspec commit (message names the two deploy blockers and the retry).
10. Read pressure first, then `scripts/deploy-when-quiescent.sh --fire` from the frozen worktree.
11. Post-deploy: profile AND boot-entry anchor (`preferred` in `/boot/loader/loader.conf`, `init=` equals the running store path).
12. Post-deploy: `journalctl -u forgejo-github-sync` shows `forgejo-github-sync-wait-wan: GitHub reachable` before the listing.
13. Prove the retry in production: one run with a `curl exit` line followed by a green `Done!`.
14. Prove the reverse leg on a scratch repo (push to GitHub, watch back-pull fast-forward Forgejo).
15. Add `forgejo_back_pull_*` and `forgejo_push_mirror_missing` metrics + Gatus checks (carried over from the 10:46 report).
16. Start back-pull from `deploy.sh` post-switch like the sync (`--no-block`).
17. Verify from the Forgejo v15 source whether push mirrors force-push; fix the code comment that currently cites a TODO row.
18. Runbook `docs/services/forgejo.md`: "Both directions" section, lock class, migrate-timeout class, WAN gate, retry.
19. `CHANGELOG.md` entry for: §16 fix, push-mirror discovery, back-pull, lock cleaner, GitHub retry, WAN gate.
20. `AGENTS.md` lessons: read pressure BEFORE launching a build (not in the same batch); never leave a module file red in the shared tree; `nix-instantiate --parse` evaluates; a gate error swallowed into a WARN-skip is a false green.
21. TODO rows: `lars/nixpkgs` decision, GitHub-only branches on 3 repos, §16 false-green path, worktree residue.
22. Trash `~/.cache/forgejo-fix/` and the worktree once ported.
23. Owner decision Q1 → then either skip-list `lars/nixpkgs` in the mirror script or raise `[git.timeout] MIGRATE` and delete the empty row once.
24. Owner decision Q2 → if pull mirrors stay: document that "both directions" covers native repos only; if flip: a separate plan (irreversible, lossy).
25. Make §16 distinguish "attribute absent" from "probe failed" (e.2).
26. Give `journalctl | wc -l` style counts a non-zero-status guard in the scripts that quote them.
27. Extend the gate idea to the other GitHub-listing units if any show the same exit 6/35 pattern (google-sync, hermes bump) — check their journals first.
28. Bound `forgejo-back-pull` per-call latency: 88 HTTPS handshakes per run took 5 min 42 s under load; consider one `ls-remote` per repo against a batched API listing.
29. Consider `Persistent=` + `RandomizedDelaySec` on the back-pull timer so it never lands on the same second as the sync.
30. Add a fixture leg for the `-wait-wan` script itself (deadline reached → rc 1 with the message; reachable → rc 0).
31. Move `mkWanGate` into `lib/default.nix` next to `mkDnsGate` once a second consumer exists (then it earns a shared home, developed in a worktree).
32. Re-run `scripts/crash-triage.sh --boots 6` after the sibling's containment and confirm the ledger row for #68 exists.
33. Check whether `forgejo-mirror-starred` is wired to any unit (it only appears in `environment.systemPackages`-side references) — if dead, delete rather than retry-harden.
34. After the next calm deploy, confirm §15 (pre-vacuum evidence gate) has the #68 evidence file the sibling report owes.
35. Confirm the `2026-12-02_12-58` report's "fixed in tree, not deployed" items rode gen-1039 (its ExecStart fix) — one `systemctl show` on the named unit.

## g) Questions I cannot answer myself

1. **`lars/nixpkgs`:** skip-list the mirror (it is a 3.6 GB fork that cannot clone in 600 s) or raise `[git.timeout] MIGRATE` (to which value) and keep trying? Today it is an empty, quarantined row.
2. **Scope of "sync in both directions":** keep the 484 pull mirrors one-way (GitHub → Forgejo) and have only native repos sync both ways — that is what is live now — or flip pull mirrors to native repos (irreversible, lossy full re-import, needs its own plan)?
3. **May I deploy E1–E3 on my own once they are green in the worktree** (patient path, pressure read first), or do you want to see the green proof first? And should I take the §16 false-green path (e.2) in the same deploy?

## State at 17:20:09

- HEAD `819b3c649`; foreign uncommitted in the shared tree (not mine, untouched): `docs/agents/secrets.md`, `docs/services/crush.md`, `docs/todo/services.md`, `modules/nixos/services/tq-agent-pool.nix`.
- Worktree `~/.cache/deploy-fix/wt` at `5b8a87766`: `M modules/nixos/services/_forgejo-scripts.nix`, `M modules/nixos/services/gate-timeout-audit.nix`.
- Boot `9d597963` (since 14:41:43); io PSI some avg10 10.68 % (avg300 22.24 %); load 54.2; last guard trip 463 s ago. `kernel.hung_task_panic` is 0 at runtime and 1 in the tree (sibling report).
- Forgejo: `forgejo.service` active; `forgejo-back-pull` green every 10 min; `forgejo-commit-graph-lock-clean` green; `forgejo-github-sync` failed at 16:47 (exit 35), next hourly run expected to go green as the 15:47 one did.
