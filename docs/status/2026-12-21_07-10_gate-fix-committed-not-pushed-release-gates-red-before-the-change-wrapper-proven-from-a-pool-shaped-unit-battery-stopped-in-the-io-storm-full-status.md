# The gate fix is committed in a private working copy of go-taskqueue and is not pushed; the release gates are red for reasons that predate the change; the wrapper is proven from a pool-shaped unit; the battery was stopped in an IO storm (2026-12-21 07:10)

**Addendum (2026-12-21 15:25, after the owner's next "execute"):** the two commits were pushed after three cheap gates were paid (the flag-count baseline, six lines over 120 characters; feature commit `2efea547`), the SystemNix side was written and the auto-commit daemon committed it within minutes, and another session's 10:31 deploy carried it live as generation 1079 (the pool runs the new package with the flag and the two bus variables; the battery's three `tq` lines PASS). The first gate on the live pool was still unobserved at 15:00 (no task completed since the switch: the provider's rate limit); a watcher (`tq-verify-proof-watch`, one day) writes each gate scope with the pool's process id to `~/.cache/go-taskqueue-gate/live-gate-proof.log`, and the queue row "Prove the pool's verify gate scope on the live pool" reads it. The record of this stretch: the `CHANGELOG.md` entry of 2026-12-21 and the runbook section named below.

**Created:** 2026-12-21 07:10 CET (the clock at report time) · third stretch of the session the owner resumed on 2026-12-20 20:22: the corrections of the 03:41 report (03:53 to 04:00), then "execute and verify, one step at a time, until everything works" (04:40 to 07:10), then this report · SystemNix `25be3fe2f` at report time · go-taskqueue working copy `~/.cache/go-taskqueue-gate/wt`, branch `gate-release` = origin/master `052f770e` + `10484e7f` + `34d19fbd`, clean, nothing pushed (the remote's master still read `052f770e` at 07:10)

**Scope line.** One piece of work ran in this stretch: the fix of the pool's verify gate, from "written and tested but not committed" to "committed, not pushed", and the research of what a release of go-taskqueue needs. Nothing in SystemNix was changed in this stretch (no module, no lock, no deploy). The owner's instruction to wait ends the stretch here; the next steps are in section f and the three questions in section g.

**Verified here** (each read between 03:53 and 07:14):

- The 03:41 report was corrected in place (20 edits: the check name I had invented, the mount failure's wording, "thirteen" for seventeen files, "17 numbered captures" for 24 files, the start of the outage, a claim of three killed runs replaced by the row's "83 claims and 0 completed", the toolchain pin marked as my reading, item 22's tmpfiles claim), indexed at the top of `docs/status/README.md`, `dprint check` printed nothing on both files, `bash scripts/check-doc-links.sh` printed `OK: no broken relative links or anchors in living docs.`; the file was tracked at 04:40.
- This shell is the owner's interactive session: `sshd` (2642) → `sshd-session` → `fish` → `crush` (365835); it is not inside the pool's cgroup.
- go-taskqueue: 227 tags; the root tag `v0.4.3` and `cmd/tq/v0.4.4` both point at `ab1eeb4b` (2026-11-24, "re-strip go directives to minor form + wave pins"); `flake.nix` still says `version = "0.4.2"` (line 77); the CHANGELOG has `## [Unreleased]` from line 7 to 403 and its last section is `## [v0.4.2]` (line 404, no date), no v0.4.3 section; 26 `go.mod` files; 132 sibling requires at `v0.4.3` in 21 of them, `cmd/tq/go.mod:13` requires the root module at `v0.4.3`; `scripts/release.sh` (346 lines) gates on a CHANGELOG section, the flake version, go.mod hygiene against already cut sub-tags, a fresh-cache re-tidy through the public proxy, `scripts/ci-local.sh`, a nix build with a web UI smoke and a clean-room compile, and its `--push` ends in a poll for a green CI run on the tag.
- The local `master` of the main checkout (`180688fb`) holds three footer-less daemon commits, all stamped 2026-12-16 18:14 (`8eb84b33`, `29a2634a`, `180688fb`; 17 files, among them the agent executor, the pool's flags and `flake.lock`); origin/master is two commits ahead of their base; no task file or footer names their task.
- CI on GitHub: the last green run on master is `afcd5f7c` (2026-11-23T23:57); the latest run on master (`49527648748`, commit `5a1de804`, 2026-12-15) fails in `govulncheck` (finding `GO-2026-7052`, reachable through the http2 package), `nix`, `test` and `cqrs-lint`, and passes `consumer`, `test-postgres`, `test-windows` and `gosec`.
- The battery `scripts/ci-local.sh`, four runs from the working copy in transient user units:
  - 05:21, as shipped: rc 1 after seconds at `check-ci: FAIL — latest CI run on gate-isolation (, "") is unknown (local HEAD: c0ece6009)`.
  - 05:24, `CI_CHECK=off`: rc 1 after 6 min 9 s at the error-lint gate: 16 `FAIL: erraudit …` lines, 170 findings in 28 files (most in `internal/executor/agent.go` with 20, `internal/queue/companion/reads.go` with 18, `cmd/tq/answer.go` and `cmd/tq/agentpool.go` with 16 each). origin/master's `agent.go` holds 22 bare error constructors; the diff of this change adds none.
  - 05:42, a scratch copy without that one leg: rc 1 after 30 s at `docs-gates gate: FAIL cadence (rc=1)`, `10 gate(s), 8 PASS / 1 SKIP / 1 FAIL`.
  - 06:55, a scratch copy without `-e`, on `gate-release`: stopped by me at about 07:11 in the IO storm after 54 steps (the journal is `~/.cache/go-taskqueue-gate/battery-4.journal`): vet, build and the Windows cross-compile passed; `tests (-race)` and `module isolation gates` each ended in `panic: test timed out after 2m0s` for `internal/executor` (122.187 s and 120.176 s), with `TestReportBodiesCarryNoSecretShapedStrings/docs/status` of `redact_reports_test.go:120` running for 1m35s at the cut, a test that reads every report body under `docs/status`; the other FAIL lines were the error-lint ones.
- Two more repository gates: `scripts/check-daemon-attribution.sh` printed `daemon-sweep attribution FAIL: 173 new unattributed-shipping sweep(s) not in scripts/daemon-sweep-baseline.txt (1743 baselined …)`; `scripts/check-push-timing.sh` printed `0 commits checked, 0 refused`.
- The toolchain pin, after the fix: run 2's log reads `check-toolchain-pins --print-floor gave '1.27' (a toolchain name needs major.minor.patch); falling back to GOTOOLCHAIN=auto` and then `GOROOT=/nix/store/92zssd8lndv5r3p3yils8iyl19wy51vy-go-1.27.4/share/go`.
- The gate change after tonight's correction: `cd internal/executor && GOWORK=off go test ./... -count=1` → `ok` in 61.657 s (on `gate-isolation`); `scripts/test-cmd-tq.sh` → `ok` in 10.865 s; `gofmt -l` on both directories is empty; root `go build ./...` is green. A bare `go test` in `cmd/tq` fails to build (`unknown field VerifyWrapper`): that module resolves its siblings from their tagged versions unless the repository's `-modfile` is used, which is the documented shape of the CLI module, not a defect.
- The commits: `e97fda9a fix(ci): pin the battery's Go toolchain only from a patch-level floor` and `732a36b5 feat(executor): give every verify gate its run and an optional wrapper` on `gate-isolation`; the same two as `10484e7f` and `34d19fbd` on `gate-release`, cherry-picked without conflict (12 files, 438 insertions, 13 deletions).
- SystemNix: the input is `github:LarsArtmann/go-taskqueue?ref=master` (`flake.nix:723`); `lib/lars-packages.nix:237` wraps the flake's package with its own `vendorHash` (`sha256-TbqKOJ57…`, comment: the pool module carries the same value); the upstream module `deploy/nixos/tq-agent-pool.nix` has `extraArgs` (line 132, rendered with `lib.escapeShellArgs` at line 216), `KillSignal = "SIGINT"`, `KillMode = "process"`, `TimeoutStopSec = "45min"`, `NoNewPrivileges`, `ProtectSystem = "full"`, `ProtectControlGroups`; the house unit is `modules/nixos/services/tq-agent-pool.nix:555-673` (`Environment = [ "GOEXPERIMENT=jsonv2" ]` at 621, `MemoryMax = "8G"` at 626); the live unit's `PATH` is the git and go store paths, `/run/current-system/sw/bin`, the per-user profile and `~/go/bin`; the test is `tests/test-tq-agent-pool.nix` (324 lines, pure eval, named legs); the runbook is `docs/services/tq.md`.
- The wrapper, from a transient system unit shaped like the pool (sudo, `User=lars`, `NoNewPrivileges`, `ProtectSystem=full`, `ProtectControlGroups`, the pool's working directory, the gate's three variables not needed): with `XDG_RUNTIME_DIR=/run/user/1000` and `DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus` the command ran in `/user.slice/user-1000.slice/user@1000.service/app.slice/tq-verify-probe-with-env-inner.scope`, printed its line, and its exit 7 came back; the same unit without the two variables printed `Failed to connect to user scope bus via local transport: $DBUS_SESSION_BUS_ADDRESS and $XDG_RUNTIME_DIR not defined` and returned 1 (outputs under `~/.cache/go-taskqueue-gate/probe/`).
- The pool: pid 3511866 at 07:10, the same as at 01:57, binary `go-taskqueue-0.4.2`.
- The pressure at 07:11: load 150.93 rising to 166.71, IO pressure `some avg10=85.07`, `MemAvailable` 9.2 GB, 30 tasks in `D` state; the two largest CPU consumers were `go list -e -json=…` at 733 % and 537 %, both from the battery; beside them a `docs-gates freshness` (99 %), another session's `nix eval … evo-x2 … toplevel.drvPath` (63.8 %), a `qwen_edit_set.py` and `llama-server`.

**Not verified here:** the battery after its step 54 (lint, nix build, `nix flake check`, the live smokes); nothing pushed, no tag cut; SystemNix unchanged in this stretch (no module edit, no lock move, no evaluation, no deploy); the four red CI jobs are known by name and the vulnerability id only; the 170 error-lint findings were counted per file and compared with origin/master for `agent.go` alone; the cadence numbers of the docs gate were not read; the three local daemon commits were built and tested as part of `gate-isolation` (executor and CLI module green) but not read line by line; the status task's record in the queue was not read; where this session's `oom_score_adj` of `-1000` comes from was not investigated; which sessions own the rest of the storm was not established; the stopped battery's unit ended `inactive` and its `go list` processes were gone at the cut, later steps never ran; whether the evo-x2 evaluation passes now was not read (another session's 06:34 report says it failed at 05:53 on a doubly set ai-meter option, repaired in tree at 06:24 and not evaluated since).

## a) Fully done

1. **The 03:41 report is corrected and indexed.** Twenty claims that were written from memory now say what was read (the list is in the scope line). Evidence: the file in HEAD, the two checks named there.
2. **The battery's toolchain pin is fixed and committed** (`10484e7f`). Cause, proven by the run: `--print-floor` answers `1.27` since the directives returned to minor form, `go1.27` is not a toolchain name, every `go env` below printed nothing, and the GOROOT probe read that as a half-extracted toolchain. The pin is now taken only from a patch-level floor; a minor-form or unreadable floor falls back to `GOTOOLCHAIN=auto` and says so. The battery passes its first steps for the first time since 2026-11-24.
3. **The gate change is finished and committed** (`34d19fbd`), with one correction found on re-reading: the baseline probe used to receive an empty task word, so a wrapper that names a unit per gate would have made `tq-verify-` for every probe, and two probes at once would have collided. The probe's `{task}` word is now `<id>-baseline` and it receives the real `TQ_TASK_ID`; the test asserts the command line of both starts and the tree, task and base of both visits. `README.md`, `CHANGELOG.md`, `AGENTS.md` (28,763 bytes of the 29,000 budget) and the glossary row (its width kept) say so.
4. **The release branch is separated from the owner's local commits.** `gate-release` is the public master plus the two commits; the three unpushed daemon commits stay on `gate-isolation` and in the main checkout, unpublished.
5. **The wrapper is proven in the pool's own sandbox shape**, with the control that shows the two bus variables are required (without them every gate would return 1, which burns attempts instead of reading as a dead gate).

## b) Partially done

1. **The release of go-taskqueue.** Two commits ready, nothing pushed, no tag. Blockers, all older than the change: the battery stops at the error-lint gate (170 findings), at the docs gate's cadence and at the sweep-attribution gate (173 unbaselined), and CI on master has been red since 2026-11-23; the release script also wants a CHANGELOG section for a version that does not exist yet, the flake version, a sweep of 132 pins and sub-tags that are pushed before its fresh-cache tidy. Effort: L.
2. **The verification of the release tree.** 54 of about 190 battery steps ran. Blocker: the box (the executor package's two-minute timeout is spent by one test that reads every report body while the disk stalls). Effort: M.
3. **SystemNix's side of the fix.** The design is settled and nothing is written: the flag through `services.tq-agent-pool.extraArgs`, the two bus variables on the pool unit, test legs in `tests/test-tq-agent-pool.nix`, a runbook paragraph, the lock bump. Effort: M.

## c) Not started

1. The push of `gate-release` to master.
2. The SystemNix edits, the lock bump, the evaluation, the deploy and the first live proof.
3. The tick of `TODO_LIST.md:1680` with `docs/todo/pipeline.md:495`, and the settling of `TODO_LIST.md:4222`.
4. The tag wave of go-taskqueue (a CHANGELOG cut of about 400 lines, the flake version, the pin sweep).
5. The repository's debt: the 170 error-lint findings, the cadence of its status reports, the 173 unbaselined sweeps, the four red CI jobs.
6. The record of the status task in the queue.
7. Where agent sessions get `oom_score_adj` `-1000`.

## d) Totally fucked up

1. **I launched a heavy battery into a storm.** I read the pressure at 04:50 (IO `avg10` 10 %) and launched at 06:55 without reading it again; at 07:11 IO pressure was 85 % with 30 stalled tasks, and the two largest CPU consumers of the box were mine. I stopped the unit at 07:11; the stop itself took 73 seconds. No other damage found. Lesson: the pressure is read immediately before every heavy launch, not an hour before.
2. **The first launch of that run did not start**, and I saw it only from the unit's state a command later; the relaunch was the one that ran.
3. **My first gate design pinned a wrong behaviour with six green tests**: the probe's empty task word. Found on a re-reading before the commit, not by a test.
4. **I printed all 227 tags into the session** where a count and a filter would have done; the context cost me the second cut of this session.
5. **Three battery runs (6 min, 6 s, 30 s) to learn what one read of the repository's own notes would have said**: that its gates have been red for weeks.
6. **Tool traps met again**: `env` and `eval` are blocked in this shell (twice), `PIPESTATUS` is absent (once), and a mistyped `grep -c '^FAIL)` cancelled a whole command, the stop of the battery included.
7. **I rebased the owner's three local commits in the working copy** before I knew I would not publish them; harmless (a private worktree) and unnecessary.

## e) What we should improve

1. **Read the pressure at the moment of every launch**, and size the launch to it: a battery that ends in `nix flake check` has no place in a storm.
2. **A private branch per change, cut from the public tip**: my change never needed the owner's unpushed commits under it.
3. **The repository's gates need one paid debt before the next release**: the error-lint findings, the report cadence and the sweep baseline are each one planned pass; until then every push there is a push onto a red battery.
4. **`scripts/release.sh` has a silent trap for the next version**: `cmd/tq/v0.4.4` exists at the old wave, so a `v0.4.4` wave would skip the CLI's sub-tag and its clean-room install would prove the old binary. The next version must be `v0.4.5` or `v0.5.0`, and the script should refuse a version whose CLI sub-tag already exists.
5. **One test spends the package's timeout on the disk** (`TestReportBodiesCarryNoSecretShapedStrings` reads every report body): under load it fails the whole module.
6. **A wrapper needs the bus variables on the pool unit**: without them the gate returns 1 and the attempt burns. This belongs in the upstream module the day a pool there sets a wrapper (it could export them itself), and until then in SystemNix's unit and its test.

## f) Things to get done next (ranked; 18 items, not padded to 50)

1. Re-run the battery on `gate-release` at a calm minute (IO pressure read first) and list every failing gate; compare that list with origin/master. High · M · Verification.
2. Push `gate-release` to master (a fast-forward of two commits) once step 1 shows no failing gate that the change adds. Critical · S · Feature.
3. SystemNix: `nix flake update go-taskqueue`, read the lock back, and check the two `vendorHash` twins if the build says the hash moved. Critical · S · Feature.
4. SystemNix: the wrapper on the pool (`extraArgs` with `--verify-wrapper` and the `systemd-run --user --scope` line), the two bus variables on the unit, test legs, and a runbook paragraph in `docs/services/tq.md`. Critical · M · Feature.
5. SystemNix: evaluate from a frozen working copy, deploy at a calm minute, read the profile and the boot entry. Critical · L · Feature.
6. The first live proof: a task's exit starts a scope named `tq-verify-<id>` under the user manager and the pool keeps its process; then tick `TODO_LIST.md:1680` with its library row and settle `TODO_LIST.md:4222`. Critical · M · Verification.
7. go-taskqueue: the tag wave, at `v0.5.0` or later (CHANGELOG cut, flake version, the sweep of 132 pins, sub-tags before the gates). High · L · Feature.
8. go-taskqueue: the 170 error-lint findings as one migration. High · L · Quality.
9. go-taskqueue: archive enough status reports for the cadence gate. Medium · S · Documentation.
10. go-taskqueue: baseline or heal the 173 unattributed sweeps. Medium · M · Quality.
11. go-taskqueue: the four red CI jobs (the http2 vulnerability needs a dependency bump; `nix`, `test` and `cqrs-lint` are undiagnosed). High · M · Bug.
12. go-taskqueue: make `release.sh` refuse a version whose CLI sub-tag exists. Medium · S · Bug.
13. go-taskqueue: give the report-body scan test a budget of its own or a smaller input. Low · S · Quality.
14. SystemNix: a `CHANGELOG.md` entry once the gate is live. Low · S · Documentation.
15. SystemNix: one bullet under Session Discipline (pressure before each launch; a wrapped gate needs the bus variables). Low · S · Documentation.
16. Find where agent sessions get `oom_score_adj` `-1000`. Medium · S · Investigation.
17. Read the status task's record in the queue. Medium · S · Verification.
18. The pool rows (`TODO_LIST.md:4223`, `docs/todo/storage.md:401`): another session's, deploy pending. High · owner or that session.

Items 1 to 6 are one chain in one session's hands; item 18 is not mine.

Harvest log: NOT HARVESTED by this report, on purpose. Items 1 to 6 continue the two open rows named in section c and stay there; items 7 to 13 belong in go-taskqueue's own list and are not minted here; items 14 to 17 get no row now because the session was stopped for this report and a `[ready]` row would be dispatched to the pool whose gate is the defect. Each is to be minted, with its library pair, when work on it starts.

## g) Questions only the owner can answer

1. **Should the gate fix go to master without a tag?** The release script's gates cannot pass tonight: the battery is red on 170 error-lint findings, the docs cadence and 173 unbaselined sweeps, all older than the change, and CI on master has been red since 2026-11-23. I recommend pushing the two commits to master now (SystemNix needs a pushed commit, not a tag) and cutting the tag wave at `v0.5.0` once that debt is paid. Or do you want the tag first, by hand, on a red battery?
2. **What belongs to the three local commits of 2026-12-16 18:14 in `~/projects/go-taskqueue`?** Seventeen files (session lineage, calibration resume, the pool's flags), committed by the daemon, on no remote and naming no task. I left them unpublished; my two commits sit on the public master without them. Are they yours to attribute and push, or mine to take with the next push?
3. **When may the pool restart for the deploy?** The switch sends the pool `SIGINT` and the unit has a 45-minute stop window, so agents in flight are cut off and the activation waits for them. Deploy at the next calm minute (I read the pressure and fire), or do you deploy it yourself at a moment you choose?
