# 2026-11-30 09:00 — buildcache / CI-runner-cache thread: resume-turn status (owner "fix it all" thread)

**Scope.** This report covers ONE turn of work (07:32 → 09:00 CET 2026-11-30) plus what was visible on disk while doing it. It resumes the 07:24 report (`2026-11-30_07-24_buildcache-runner-cache-cap-thread-full-status-…`), which owns the longer history.

**Verified this turn (command → reading):**

| Fact                 | Command                                                | Reading                                                                                                                                                                                   |
| -------------------- | ------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Date                 | `date`                                                 | 2026-11-30 09:00 CET                                                                                                                                                                      |
| Boot                 | `/proc/sys/kernel/random/boot_id`                      | `854ac6dc-…` (unchanged since the 07:24 report; no reboot)                                                                                                                                |
| SystemNix HEAD       | `git rev-parse --short HEAD`                           | **`4a2a50c94`** at report time (`1785b0834` at turn start; daemon moved it)                                                                                                               |
| Running system       | `readlink /run/current-system`, newest `system-*-link` | gen 1036, both agree                                                                                                                                                                      |
| Disks                | `df -h / /mnt/buildcache`                              | `/` 492G/72%; `/mnt/buildcache` **158G/77%** (was 180G/87% at 07:32: the 90% GC fired in between)                                                                                         |
| Stopgap cap timer    | `systemctl list-timers --all`                          | `forgejo-runner-cache-trim-stopgap.timer` present, last 06:42:49, next 18:00                                                                                                              |
| Boot vs gen 1036     | `ps -o lstart= -p 1` vs link mtime                     | PID 1 started 2026-11-29 14:17:48; gen 1036 linked 2026-11-30 00:01:35 → **the boot predates the generation**                                                                             |
| dnsblockd checkout   | `git status`/`log`/`rev-list origin/HEAD..HEAD`        | 9 ahead of origin; templ fix UNCOMMITTED; 5 further uncommitted files (`internal/db/*`, `internal/tracking/retention.go`, `sql/queries/tracking.sql`) that are NOT mine (another session) |
| media-atlas checkout | same                                                   | 51 ahead of origin, clean tree                                                                                                                                                            |
| CV hook fix          | harness `~/.cache/buildcache-fixall/hooktest.sh`       | 5/5 cases pass against the function extracted verbatim from `.githooks/pre-commit`                                                                                                        |
| CV self-tests        | `--self-test` on both scripts                          | writability-probe 12 checks PASS; e2e-env-check 7 cases PASS                                                                                                                              |
| CV e2e app           | `nix-store --realise` of the `cv-e2e` drv + `bash -n`  | builds, parses, rendered lines 70–74 carry the new exemption                                                                                                                              |

**NOT verified this turn:** the stopgap timer's unit file content (only its presence was listed); `ci_runner_cache_*` metrics (not re-queried); the cap figure (40.53 GiB is the 06:43 reading, not a fresh one); whether the dnsblockd templ fix still builds (its tree now carries a foreign session's uncommitted edits); anything in the 14 repos with uncommitted cache fixes; CV `go-env.sh` behaviour (read, not run); the SystemNix edits in HEAD (no eval this turn).

---

## a) FULLY DONE

1. **Re-pinned state** (table above). No reboot, stopgap intact, HEAD moved under me as expected.
2. **CV probe diff reviewed line by line** (`scripts/lib/writability-probe.sh`, `scripts/e2e-env-check.sh`, `AGENTS.md`, `TODO_LIST.md`). Findings: sound. The exemption list exists once (`CV_STANDARD_CACHE_ROOTS`, overridable for tests), non-standard `/mnt/*` is still rejected, the write+read-back probe decides for exempt paths, and a test proves an exempt path that fails the probe still REFUSES.
3. **CV `.githooks/pre-commit` `redirect_dead_cache`**: a value under a standard cache root is no longer redirected on the `/mnt` prefix alone; the probe decides. The lib-less fallback defines a strict `cv_standard_cache_path` (nothing exempt), so a missing lib keeps the old behaviour.
4. **CV `nix/apps.nix` e2e wrapper**: `GOCACHE`/`GOMODCACHE` `/mnt/*|""` cases replaced by the same rule (empty, or `/mnt/*` and not standard → redirect).
5. **Evidence for 3 and 4**: five hook cases + both self-tests + rendered-app parse (table above).

## b) PARTIALLY DONE

1. **CV standard-root honouring.** Two sites done; **`scripts/go-env.sh` still skips EVERY `/mnt`-rooted explicit value** (its self-test case 7 asserts exactly that, line ~121). Live impact today is nil because the ambient env carries `~/.cache/go-*` symlink paths, not `/mnt/...`, but a user who exports the real path gets silently overridden. Not touched (outside the two sites named in the handover).
2. **Deploy of the real cap timer.** SystemNix edits are in HEAD and eval-proven at `e20de8f94` (previous session); blocked on two unpushed upstream repos. Stopgap covers the cap meanwhile; it has **no OnFailure** and dies at reboot.
3. **dnsblockd templ fix.** Applied, built and vetted at 07:24, uncommitted; the repo now also holds another session's uncommitted db/tracking edits, so a pathspec commit of my two files is still possible but a build re-check is needed first.
4. **Disk cleanup.** `/` 79%→72%; buildcache 87%→77% (the GC did that, not me). `~/.local/share/Trash` 50G, `crm-diag` 15G, `healthcheck` 4.2G remain.

## c) NOT STARTED

- Owner-data and owner-decision deletions: Trash recordings, `m365fix/legacy.duckdb` 22G, `ojev-lab` LFS weights, Samsung Go subvols (~162G).
- Pushes (dnsblockd, media-atlas). Never pushed without word.
- Retire stopgap / first real timer run / GC root removal.
- `swap-to-buildcache.sh` deletion: correctly still pending, boot predates gen 1036.
- 14 repos' cache fixes uncommitted.
- `go-env.sh` `/mnt` skip (b.1).
- The long tail of the 07:24 report §f (50 items) beyond what is listed here.

## d) TOTALLY FUCKED UP!

Nothing new broke this turn. Honest list of this turn's stumbles:

1. **First `multiedit` was refused** ("read the file first") after I had only grepped/sed'd the hook and apps.nix. Rule 1 of the global AGENTS file; cost one round trip.
2. **Second apps.nix edit failed** because my `old_string` dropped the `/` in `/mnt/*`. Caught by the tool, not by me.
3. **Test harness failed silently three times** (`set -e` killing `out="$(...)"`, then `grep -c` rc 1, then a `sed` with `/` inside an `s///`), and on the fourth run produced a **false FAIL**: `export -f cv_standard_cache_path` skipped the lib's top-level `CV_STANDARD_CACHE_ROOTS` default, so the child shell treated the standard root as non-exempt. I nearly "fixed" working hook code. The hook is fine; the harness was wrong.
4. **Rendering the e2e app took three attempts** (`.program` is a store path string; `nix build` of it errors on context; the working verb was `nix-store --realise <drv>`).

Carried over from before this turn (unchanged, see the 07:24 report): evo-x2 eval in HEAD broken ~8 min twice; four stopgap arms; `nix build <drv>` no-op; lock float before a build proof; sloppy trash purge.

## e) WHAT WE SHOULD IMPROVE!

1. **A reusable hook-function test**, not an ad-hoc harness: `redirect_dead_cache` has no self-test in the scripts-self-tests lane. Add one (source lib + function in the CHILD shell; that is the trap I hit).
2. **One exemption list, four consumers**: `writability-probe.sh`, `e2e-env-check.sh`, the hook, `apps.nix` honour it; `go-env.sh` does not. Either migrate `go-env.sh` or document why it differs.
3. **Upstream pushes should not be the only path to a deploy.** Two repos' unpushed tips held a SystemNix deploy for hours. A standing rule (agent may push owner repos after a green build) or a pre-deploy check that names the unpushed inputs early.
4. **Stopgap has no OnFailure and no reboot persistence.** If the box resets before the deploy, the cap is gone silently. Add an OnFailure unit to the stopgap, or deploy before the next reboot risk.
5. **Stop writing test harnesses inline in one `bash` call.** Write the harness file first, run it, read it; the three silent failures were all quoting/`set -e` artefacts.
6. **buildcache sits at 77% with a daily 90% GC and a 66G `go-build`.** The cap on the runner cache is live; the Go cache has no cap. The `[decision]` go-build size-cap row is the right owner question.

## f) Next (this thread only; ≤50)

Already harvested in `docs/todo/{services,storage,upstream,pipeline}.md` from the 07:24 report are items 1–12 below in the same wording; they are listed here for completeness and **deliberately not re-harvested** (no new rows minted).

1. Owner: push dnsblockd (templ fix) + media-atlas → unblocks deploy. `[blocked:push]`
2. Then: `nix flake update dnsblockd media-atlas`, frozen-worktree eval + keep-going realise, `deploy-when-quiescent.sh --fire`. `[blocked:push]`
3. Verify the real cap timer's first run; stop the stopgap; remove the `trim-unit` GC root. `[blocked:deploy]`
4. Add OnFailure to the stopgap timer (or accept the gap until deploy). **new**
5. Delete `swap-to-buildcache.sh` after a boot on gen ≥1036. `[watch]`
6. CV: migrate `scripts/go-env.sh` to the shared exemption (update its self-test case 7). **new**
7. CV: add a `redirect_dead_cache` self-test to the scripts-self-tests lane. **new**
8. CV: commit the four+two files by pathspec once there is a word to commit (tree has foreign `internal/*` edits). **new**
9. dnsblockd: pathspec-commit the two templ files once there is a word; re-run `go build ./cmd/dnsblockd` first because of the foreign uncommitted edits. **new**
10. Owner: `m365fix/legacy.duckdb` 22G delete vs compact. `[decision]`
11. Owner: `ojev-lab` LFS weights. `[decision]`
12. Owner: `~/.local/share/Trash` 50G. `[blocked:user]`
13. Owner: Samsung Go subvols ~162G retirement. `[blocked:user]`
14. Owner: CI runners sharing the standard caches. `[decision]`
15. Owner: `go-build` size cap. `[decision]`
16. `crm-diag` 15G (active session) and `healthcheck` 4.2G: confirm owners, then trash. **new**
17. 14 repos: commit the cache fixes. **new**
18. Re-check `ci_runner_cache_bytes` + the Gatus check once the real timer exists. **new**
19. `arm-unit-stopgap.sh` as a reusable script (the four arms were hand-rolled).
20. Lock-float build-proof step before any deploy.
21. runtimeInputs audit leg for `writeShellApplication` scripts (pipeline row).
22. Trash-prune loop for `~/.cache/.Trash-1000` (it reached 26G unnoticed).
23. `~/go/pkg/mod` decision (Samsung vs buildcache).
24. Split-brain doc fixes named in the 07:24 report.
25. Lint + VM test follow-ups named in the 07:24 report.
26. Clean `~/.cache/buildcache-fixall/` and `buildcache-ci-trim/` once the deploy retires the stopgap (keep `stopgap.sh` + GC root until then).

Items 27–50 of the 07:24 list still stand unchanged; not repeated.

## g) Questions I cannot answer myself

1. **Pushes:** may I commit (pathspec) and push `dnsblockd` and `media-atlas` after a green local build, or do you push? A standing yes/no changes items f.1, f.8, f.9, f.17 permanently.
2. **`/mnt/buildcache/go-build` is 66G on a 220G disk with a 90% GC.** Should it get a size cap (and roughly what number), or is the daily GC wipe the intended behaviour?
3. **Deletions that are yours to call, one answer each:** `~/.local/share/Trash` 50G (keep recordings?), `m365fix/legacy.duckdb` 22G (delete/compact), Samsung Go subvols 162G (delete?).

---

**Waiting for instructions.** Nothing further started.
