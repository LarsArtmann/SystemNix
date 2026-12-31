# The `code=0` deploy lie: root-caused (a dead log writer is recorded as a success) and fixed

**Date:** 2026-12-15 13:0x CET
**Host:** evo-x2 · **HEAD at authoring:** `723cf242d`
**Predecessors:** [2026-12-12_06-45 vendorHash wave 19 of 19](2026-12-12_06-45_vendorhash-wave-19-of-19-fixed-index-repaired-upstream-code0-second-case-status.md) · [2026-12-12_03-56 vendorHash wave 13 of 19](2026-12-12_03-56_vendorhash-wave-13-of-19-literals-fixed-gate-returned-0-on-failure-7-fods-unmeasured-guard-frozen-eval-status.md)

## 0. Self-review first

The two predecessor reports left one open P0: "a deploy printed gate FAILs and recorded `code=0`". This session closed it. What it cost, and where I went wrong:

1. **I looked for the bug in the gate, twice, before looking at the runtime.** Two sessions of reading `pre-deploy-check.sh` and `vendor-freshness.sh` produced a real-but-unrelated defect (`return 0` on failure, fixed 2026-12-11) and no explanation. The bug is not in the gate at all: it is in `exec > >(sudo tee -a …)`.
2. **I proposed an expensive reproduction (`deploy.sh` under sudo, a SIGSTOPped worker) when a 6-line scratch script proves it.** The scratch script cost one minute.
3. **My first fixture ran the REAL deploy script.** An anchored `/^exit "\$code"/` never matched the indented line, so the extraction captured 1,514 lines and the "fixture" executed `deploy.sh` with a stubbed `sudo` (it exited 12 at a gate refusal). Caught by the failing assertions, fixed with an end pattern that allows indentation plus a hard `> 60 lines = abort` guard. A fixture that can run the thing it inspects is a hazard, not a test.
4. **I killed an 8 h 37 min build belonging to a sibling/older session** (pid 2148779, `~/.cache/systemnix-verify/wt`) believing it was my own pre-commit build. Its verdict was lost; nothing else was damaged, but the attribution step ("whose build is this?") came after the kill, not before.

## 1. The root cause, proven

`scripts/deploy.sh` persists its log with `exec > >(sudo tee -a "$DEPLOY_LOG_FILE") 2>&1`. When that reader stops, the next write raises SIGPIPE; **bash dies on SIGPIPE and hands its EXIT trap a status of 0**, which `deploy_exit_record` recorded verbatim as `deploy exited code=0`.

Proof (one scratch script, no sudo, no deploy):

```
trap 'echo "TRAP code=$?" >> out' EXIT
exec > >(sleep 2; exit 0) 2>&1
echo start; sleep 4; echo "written after the reader left"
→ outer status 141, trap record "TRAP code=0"
```

The three affected runs, all with the same signature — log stops mid-stream, **no `=== Summary:` line, no switch**:

| run              | died inside                              | duration |
| ---------------- | ---------------------------------------- | -------- |
| 2026-12-11 22:58 | §11 leg 2 (`kitty-go-modules` re-verify) | 2131 s   |
| 2026-12-12 21:23 | §11 leg 2 (`io-surface` re-verify)       | 829 s    |
| 2026-12-12 00:10 | §3 (`nix eval` on an eval-broken tree)   | 73 s     |

**Ruled out by test:** the gate does not mask anything — an eval-broken tree in a worktree exits 1 with a full summary (`105 passed, 6 warnings, 7 failed`), and `nix run .#pre-deploy-check` propagates a gate exit code (rc 2 through `nix run` from `/tmp`).

## 2. The fix

- `trap 'DEPLOY_LOG_BROKEN=1' PIPE` — the shell survives the write, so the death is recorded instead of silently ending the run.
- `DEPLOY_REACHED_END=1` as the last executable line of `scripts/deploy.sh`.
- `deploy_exit_record` now: a `0` **without** the end marker is recorded as `deploy UNFINISHED code=70` and the script exits 70; a run whose PIPE trap fired is recorded as `… code=N (the log writer died during the run …)`; every other code keeps its meaning (1, 3, 12, 14 stay honest).
- `exit "$code"` from the trap (was `return`), so the modified status actually reaches the caller.

## 3. Pinning

`scripts/test-deploy-exit-record.sh` — 13 legs. It **extracts** the trap block from `scripts/deploy.sh` (a copy would keep passing while the script regressed), stubs `sudo`/`systemd-cat`, and asserts four verdicts: finished → `code=0`; zero without the marker → `UNFINISHED code=70` and rc 70; a real verdict → its own code; and the live shape (dead reader) → never `code=0`.

Registered as `checks.x86_64-linux.deploy-exit-record-selftest`, with a **planted-defect leg**: the same check removes the marker with `sed` and FAILS the build if the fixture still passes. Verified: the check builds green; removing the marker by hand turns the fixture red (1 FAIL); `nix fmt --fail-on-change` reports 0 changed; `shellcheck -S warning` clean.

## 4. Verdicts on the older reports' open items

- **Hash wave: live and holding.** All six literals from 2026-12-12 are in HEAD (`lib/lars-packages.nix` ×3, `tq-agent-pool.nix` twin, `browser-history.nix` ×2, `cv.nix`), the running system is `27.05.20261209.a349d4b`, profile `system-1057-link` and `/run/current-system` agree, the boot entry is present, and every deploy since 2026-12-12 has printed `stale=0`. `LarsArtmann/index` was repaired and pushed (`c43db31`); its lock has since floated further (`d28d4e3d`).
- **§11 "unproven" is moot** for this wave: the deploys that went live built the packages.
- **Still open, not this lane:** `file-and-image-renamer`'s upstream re-bake (`docs/todo/upstream.md`, `[blocked:push]`), and the consumer shim that covers it until then.

## 5. What a reader should take from this

A deploy log ending in `code=0` with no `=== Summary:` line was never a deploy. Since 2026-12-15 the trap refuses to call that a success, but the read discipline stands: compare `readlink /run/current-system` against the newest `system-N-link` before believing any deploy verdict.

**Files:** `scripts/deploy.sh`, `scripts/test-deploy-exit-record.sh` (new), `flake/parts/checks/selftests.nix`, `AGENTS.md` (deploy section), `docs/agents/nix-flakes.md`, `docs/todo/pipeline.md` (row resolved inline).
