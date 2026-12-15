# Status report: the nightly flake walk exists as a script that has never run; the battery change is live in four deploys; the walk's follow-ups sat four days outside every queue

**Scope line (VERIFIED vs NOT VERIFIED), HEAD `4c398290f` (read 05:12 CET, 2026-12-15; the daemon commits every few minutes, so a later reader re-pins).**

Verified in this session (2026-12-15 03:27 to 05:31 CET), each with the command that produced it:

- `scripts/flake-walk.sh` exists (650 lines, untracked at report time): `bash -n` rc 0; `shellcheck --external-sources` (0.11.0, default checks) rc 0 after two `SC2329` directives on the trap-invoked functions; `shfmt -d -ln bash -i 2 -ci` rc 0.
- The script has **never been executed**: no selftest exists, and it was not run once by hand.
- Token hiding is implementable by construction: `bash ~/.cache/flake-walk/probe-token.sh` printed `fields=3 tokchars=40` for the default environment and `fields=2 tokchars=0` with `HOME` and/or `XDG_CONFIG_HOME` redirected, for `/run/current-system/sw/bin/nix config show` (a shape read, no value printed).
- Real nix 2.35.6 error shapes, captured from five throwaway flakes in 2 s (`~/.cache/flake-walk/probe-shapes.sh`, outputs under `~/.cache/flake-walk/samples/`): a bare `error:` headline with trace frames and an indented `       error: <message>` line; a single-line `error: undefined variable 'this'` with an `at` frame; top-level messages `evaluating flake...`, `checking flake output 'checks'...`, `checking derivation <attr>...`, `trace: <text>`; a fetch error `unable to download 'https://api.github.com/…/commits/HEAD': HTTP error 404`.
- `nix flake check --help` (2.35.6) lists `--all-systems`, `--no-build`, `--no-write-lock-file`, `--override-input`, `--impure` and **no `--keep-going`**.
- A check that is a plain path prints `flake attribute '…' is not a derivation` on 2.35.6, not `is not valid`.
- The battery change is live in behaviour: the four newest deploy logs (`2026-12-14_10-21-50`, `2026-12-14_14-30-29`, `2026-12-14_21-59-50`, `2026-12-15_00-28-22`) each carry the new step-1 line (`the whole-flake walk runs off the deploy path`, count 1) and none carries the old `pass "nix flake check --no-build"`. Their exit lines: code 3, 3, 0, 3 (read, not interpreted).
- `/run/current-system` equals the target of `system-1055-link` (05:14).
- Box at 05:09 to 05:31: load 229, io PSI some avg10 92.5 %, memory PSI some avg10 14.9 %, MemAvailable 35.5 GiB, SwapFree 32.0 GiB; the guard's `/var/lib/memory-emergency-guard/last-trip` (world-readable) is dated 05:30:01.

NOT verified here:

- No nix evaluation or build ran in this session: the `pre-deploy-check` wrapper derivation (`flake/parts/apps.nix:264`) is still unbuilt since `0165cd03c`; `deploy-pipeline-selftest` and every other check were not run through nix; the evo-x2 toplevel was not evaluated. Reason: the calm band of the admission gate (io and memory PSI some avg10 under 20 %, no guard trip in 30 min) did not open while I looked (72 % to 93 % at every reading over four days of calendar time).
- The `is not valid` benign class of the classifier was not reproduced this session (see above); it rests on the documented vocabulary in `scripts/lib/vendor-freshness.sh:108-141`.
- The commit contents of `8f9fbdf3f`, `050cbd56a`, `0165cd03c`, `8cb60cd70` (2026-12-11) and the 107 ok / 0 FAIL run of `scripts/test-deploy-pipeline.sh` are pinned from that day's session and were not re-read or re-run today; only `0165cd03c`'s diff was re-read (the removed step 1).
- The 33 follow-ups of the 2026-12-11 16:43 report were not re-read; whether any landed is unknown to this report.
- `scripts/session-start-probe.sh` was not run (git state and pressure were read directly).
- Nothing here says whether the three walk options I chose match what the owner wants (section g).

## a) FULLY DONE

| # | What | Evidence | Scope |
| --- | --- | --- | --- |
| 1 | The whole-flake walk left the pre-deploy battery | `0165cd03c` (2026-12-11 16:14): step 1 removed from `scripts/pre-deploy-check.sh`, one output line and a dated why-comment left in its place; live in four deploys since (scope line) | `scripts/pre-deploy-check.sh` |
| 2 | The pipeline test follows the battery | `8cb60cd70`: section B of `scripts/test-deploy-pipeline.sh` and a tripwire that no non-comment `flake check` remains in the battery; 107 ok / 0 FAIL and the negative leg proven on 2026-12-11 (not re-run today) | `scripts/test-deploy-pipeline.sh` |
| 3 | Two stale claims corrected | `8f9fbdf3f` (re-measure paragraph in `docs/agents/nix-flakes.md`), `050cbd56a` (`AGENTS.md` crush.db seconds clause), both 2026-12-11, not re-read today | docs |
| 4 | Row "pre-deploy check 1 (flake check): warn only when a benign error line is present" closed on both surfaces as superseded | `TODO_LIST.md:4120`, `docs/todo/pipeline.md:1263`; gate read `OK: TODO queue/library structure clean`, WARN 155 unharvested reports unchanged before and after (2026-12-11) | queue |
| 5 | Row "Consolidate check #1's inline benign-class awk into `vendor_freshness_real_errors`" found obsolete and closed on both surfaces with this report | check #1 no longer exists; ticked at `TODO_LIST.md:4114` and `docs/todo/pipeline.md:1259` (2026-12-15) | queue |
| 6 | `scripts/flake-walk.sh` written: once-per-tree key, calm gates (memory floor, deploy in flight, admission gate with its force escape removed), mid-walk deploy yield, signal handling, five verdicts, stamps, log retention, eight `flake_walk_*` gauges, `--force` | lint-clean (scope line); **never run** (section b) | new file |
| 7 | The walk's classifier is derived from real nix 2.35.6 output, not from memory | `~/.cache/flake-walk/samples/*.out`, five shapes (scope line) | design input |

## b) PARTIALLY DONE

**B. The nightly walk (the owner's replacement for the battery step).**

- Works now: nothing runs. The script is text that passes three linters.
- Open, in order: (B2) `scripts/test-flake-walk.sh`, fixtures for every verdict (pass, partial, fail, inconclusive fetch/lock/killed, yielded, interrupted, each skip reason) and mutation legs, each proven to fail the suite; (B3) `flake-walk-selftest` in `flake/parts/checks/selftests.nix`; (B4) `modules/nixos/services/flake-walk.nix` (timer, sandbox, `privateInputAccess`, `memoryFloorGiB`, `memoryMaxGiB`), enabled for evo-x2 in `platforms/nixos/system/configuration.nix` (the only host that imports it), created and `git add`ed in one batch with a parse in the same batch; (B5) three SigNoz rules in `modules/nixos/services/_signoz-alerts.nix` (fail verdict; tree due over 12 h; unit silent over 3 h), edit and `nix-instantiate --parse` in one batch; README and FEATURES module counts re-stamped; (B6) runbook `docs/services/flake-walk.md` and the docs that still describe the battery walk; (B7) the nix proofs; (B8) close-out.
- Blocker for B7 only: the IO storm (scope line). Everything else is plain writing and `bash`-level testing.
- Effort: B2 M, B3 S, B4 M, B5 S, B6 M, B7 M in a calm window, B8 S.

**A4. The `pre-deploy-check` wrapper derivation** (`flake/parts/apps.nix:264-289`, a `writeShellApplication` over the edited script): unbuilt since `0165cd03c`, four days. The build is what runs shellcheck over the wrapper with its final header. Effort S; blocked on a calm window.

## c) NOT STARTED

- B2 to B8 above (B2 was the next step when the session was interrupted).
- The removal docs sweep: `docs/agents/nix-flakes.md` "flake-check memory profile" (lines 146 to 174 still describe the battery and hook walks without the timer), `AGENTS.md` Prevention Layers and Build & Deploy, `docs/CONTRIBUTING.md`, `docs/services/dnsblockd.md`. Wanted: yes, the 2026-12-11 report's title already named it.
- `FEATURES.md` row for the walk and the `CHANGELOG.md` entry for the removal plus the walk.
- Negative-test legs in `scripts/negative-test-lints.sh`, if the module gains an eval-time assertion (for example "repo must be set when enabled").
- No pre-deploy or post-deploy leg is planned, by design: the walk is a timer, not a deploy gate.

## d) TOTALLY FUCKED UP

1. **The walk's follow-ups were never harvested, and the work vanished for four days.** The 2026-12-11 16:43 report carries 33 follow-ups in section f, among them the nightly walk the owner had just ordered; none was written into `TODO_LIST.md` or a domain library. The session was interrupted that day, and from 2026-12-11 18:13 (the last edit of that session) to 2026-12-15 03:27 nothing happened: no queue row existed, so neither the pool nor a later session could pick the work up. Severity: the replacement for a removed gate did not exist for four days (next item). Root cause: I treated "in flight in this session" as a reason not to mint rows; `AGENTS.md` says a report self-harvests at authoring time. Mitigation: this report mints one queue row and its library entry (Harvest note below); the 33 older items are still unharvested (they are inside the gate's WARN 155).
2. **Since 2026-12-11 the deploy path has no automatic whole-flake verdict, and its replacement is not deployed.** The removal went live in four deploys while the timer exists only as this script. What still evaluates the whole flake automatically: the pre-commit hook's own walk on eval-relevant commits (`docs/agents/nix-flakes.md:174`) and nothing else (CI is red and not a gate). Not covered until the timer deploys: commits the hook does not walk (daemon commits with `--no-verify`, docs-only pushes, `--no-verify` lock waves). Severity medium: the deploy target itself is still gated (battery step 2, the evo-x2 toplevel eval); what is ungated is every other output of the flake.
3. **A design detail came from memory and was wrong until probed.** The walk's command line was designed with `--keep-going`; nix 2.35.6 has no such flag for `flake check`. Caught by reading `--help` before writing the file; had it shipped, every walk would have ended `inconclusive (exit-1)` with a usage text. No live damage.
4. **A probe of mine measured the wrong thing for one round.** `nix config show | grep -c '^access-tokens = '` answered 1 with the user config hidden, because nix prints the empty setting as `access-tokens = ` too; the first reading ("hiding the config does not hide the token") was wrong and would have killed decision 1. The shape probe (field count, token length, line hash) corrected it within minutes. Lesson: a credential's presence is a property of its value, so count its shape, never its key's line.
5. **The benign class `is not valid` is unverified on this nix.** My probe of a non-derivation check produced `is not a derivation`, which the classifier counts as a real error (correct). Whether `--no-build` on this flake still prints `path '…' is not valid` at all is unknown until the first real walk; if it never does, the class is dead vocabulary and `partial` can never occur.
6. **The 650-line script was written before any test existed.** Three linters pass and nothing proves one verdict. A script with five verdicts, six skip reasons and three kill paths written without a single execution is the wrong order; the harness comes first next time.
7. **`AGENTS.md` still prescribes `env jq` for the Go-builtin jq trap, and `env` is blocked.** In this yolo session a typed `env | grep …` was refused: `blocked: env is a dangerous command, and yolo mode blocks dangerous commands without asking` (live, once, 2026-12-15 05:0x). The recipe at `AGENTS.md:157` fails by construction on a current session. Severity low, reach every session. Fix on sight in this report's batch: `bash -c 'jq …'` or `/run/current-system/sw/bin/jq`. The same sentence sits in the read-only global `AGENTS.md` (crush-config repo), which I cannot edit from here.

## e) WHAT WE SHOULD IMPROVE

1. **Mint the queue row before the first edit of any ordered feature.** A GO on a design ends with a row in `TODO_LIST.md` plus its library entry, marked in progress; an interruption then costs hours, not days. Impact: this exact four-day stall.
2. **Capture the real output of a tool before writing a parser for it.** The probe script took two seconds and produced five shapes the classifier now rests on; the same step for the removed battery step would have shown `--keep-going` does not exist.
3. **Write the harness before the script.** For a state machine like this walk (verdicts, stamps, signals) the fixtures are the specification.
4. **Run storm-blocked proofs as patient units, not as waiting sessions.** This repo has `psi-wait-gate` and `scripts/deploy-when-quiescent.sh`; a transient user unit that runs the nix proofs when the band opens would have closed A4 days ago. Candidate: a small runner script around the existing gate.
5. **Tie queue hygiene to behaviour changes.** Removing check #1 obsoleted two row pairs; one was ticked on the day, the other four days later. The grep over the queue belongs in the removal's change.
6. **Keep a "shape, not value" probe recipe for credentials** (the token probe in this report) in the runbook of every unit that is meant to run without a token.
7. **Process note for report-then-wait under interruption:** the compaction and the interruption both landed while a file was half-written in spirit (script done, harness not). A checkpoint that names the next single file to write ("B2: scripts/test-flake-walk.sh") made the resume possible; keep that line at the top of every checkpoint.

## f) Next tasks (ranked; the first is harvested, the rest are its checklist or later work)

| # | Task | Impact | Effort | Category |
| --- | --- | --- | --- | --- |
| 1 | Write `scripts/test-flake-walk.sh`: one fixture per verdict and skip reason, a real throwaway git repo for the tree key, the real admission gate script with its PSI and trip seams, a fake nix, and mutation legs (force escape not removed, a verdict class removed, the mid-walk poll removed, the memory floor removed, the tree key without the diff, the kill fallback removed, `fail` exiting 0, the min-interval skip removed, the block boundary removed, a damaged stamp crash, the deploy gate removed) each proven to fail the suite | Critical | M | Quality |
| 2 | Run it against `scripts/flake-walk.sh` and fix what it finds; re-run lint | Critical | M | Bug |
| 3 | Wire `flake-walk-selftest` into `flake/parts/checks/selftests.nix` (needs `git` and `util-linux` in the check's inputs) | Critical | S | Quality |
| 4 | Write `modules/nixos/services/flake-walk.nix`: `Type=oneshot` unit as the primary user, `ProtectSystem=strict` with `StateDirectory`/`CacheDirectory`, `XDG_CONFIG_HOME` into the cache dir and `InaccessiblePaths` on `~/.ssh` for `privateInputAccess = "none"`, `MemoryMax` above the 17 to 24 GiB walk with `MemorySwapMax`, `CPUWeight`/`IOWeight` below default, `SuccessExitStatus = [ 143 ]`, `TimeoutStartSec` above the script budget, timer every 30 min with `Persistent`; create, `git add` and `nix-instantiate --parse` in one batch | Critical | M | Feature |
| 5 | Enable it for evo-x2 in `platforms/nixos/system/configuration.nix` with the repo path (re-read the file first: other sessions edit it) | Critical | S | Feature |
| 6 | Re-stamp the module counts (`README.md:82`, `FEATURES.md:29`) from `nix eval .#nixosModules` in the calm window | High | S | Documentation |
| 7 | Three SigNoz rules in `modules/nixos/services/_signoz-alerts.nix`: `flake_walk_last_verdict{verdict="fail"} == 1`; `flake_walk_due_since_unix > 0 and time() - flake_walk_due_since_unix > 43200`; `time() - flake_walk_last_run_unix > 10800`; edit and parse in one batch | High | S | Feature |
| 8 | Runbook `docs/services/flake-walk.md`: decisions (token-free by construction, 30 GiB floor, yields never evicts, 6 h minimum interval, 3 attempts), verdicts, how to force, how to read a stamp, the token-shape probe | High | M | Documentation |
| 9 | Docs sweep for the removal (section c): `docs/agents/nix-flakes.md`, `AGENTS.md`, `docs/CONTRIBUTING.md`, `docs/services/dnsblockd.md` | High | M | Documentation |
| 10 | `FEATURES.md` Scheduled Tasks row and the `CHANGELOG.md` entry (removal plus walk) | Medium | S | Documentation |
| 11 | Calm window: build the `pre-deploy-check` wrapper (A4) and `flake-walk-selftest`, run `deploy-pipeline-selftest` through nix | High | S | Quality |
| 12 | Calm window: eval the evo-x2 toplevel with the module enabled; `nix flake check --no-build` target legs | Critical | M | Quality |
| 13 | Deploy, then read the first verdict: `systemctl list-timers flake-walk.timer`, the `.prom` file, the journal, and one forced walk (`touch /var/lib/flake-walk/force; systemctl start flake-walk.service`) | Critical | S | Feature |
| 14 | Run the classifier over the first real log and reconcile the vocabulary (keep the log as a committed fixture, trimmed) | High | S | Quality |
| 15 | Settle the `is not valid` class: capture a real sample or drop `partial` | Medium | S | Quality |
| 16 | Record the walk's measured duration and `memory.peak` under the unit and tune `memoryMaxGiB` | Medium | S | Quality |
| 17 | Negative-test legs in `scripts/negative-test-lints.sh` if the module gained an eval-time assertion | Medium | S | Quality |
| 18 | Harvest or explicitly retire the 33 follow-ups of the 2026-12-11 16:43 report | High | M | Cleanup |
| 19 | `AGENTS.md:157`: replace the `env jq` recipe (done in this report's batch; verify the daemon kept it) | Medium | S | Documentation |
| 20 | Owner: the same `env jq` sentence in the global `AGENTS.md` (crush-config repo, read-only from here) | Medium | S | Documentation |
| 21 | Read the three `code=3` deploy exits since the removal and classify them (read here, not interpreted) | Low | S | Bug |
| 22 | Confirm the pre-commit hook's own walk still completes on this box (17 to 24 min inside a hook); it is the only automatic gate until item 13 | Medium | S | Bug |
| 23 | A patient runner for storm-blocked proofs (`psi-wait-gate` in a transient user unit) | Medium | M | Quality |
| 24 | Confirm the daemon committed `scripts/flake-walk.sh` (untracked at report time) | High | S | Cleanup |
| 25 | After the first live verdict: add a pre-deploy leg that reads `flake_walk_due_since_unix` as an advisory, never a gate | Low | S | Feature |
| 26 | Archive pass on `docs/status/` (the live list is long; the gate's WARN 155 unharvested reports includes this report's predecessors) | Low | M | Cleanup |
| 27 | Decide whether a FAIL verdict should also page Discord (`onFailureP0`) instead of the desktop toast alone (question g.3) | Low | S | Decision |

## g) Questions I cannot answer myself

1. **Fetch rights of the walk unit.** I chose `privateInputAccess = "none"`: the unit cannot read the GitHub token (proven hideable, scope line) nor `~/.ssh`, so a private `github:` input that is not already in the store ends the walk `inconclusive` with a toast, and it retries three times. I cannot measure how often that happens before the timer runs. Keep the token-free default, or should the unit read the on-disk token so a walk always finishes?
2. **Cadence.** I read "nightly, PSI-gated, once per tree hash" as: a tick every 30 minutes, a walk at the first calm tick after the tree changes, at most one walk per 6 hours, never during a deploy. Is that what you meant, or do you want one fixed nightly slot?
3. **Alert channel for a FAIL verdict.** Today a failed walk exits 1 and fires the desktop toast (one per unit per hour) plus a SigNoz warning rule. Should a FAIL also page Discord (`onFailureP0`), which no other build-tooling unit does today?

## Harvest note

- Minted with this report (intake control: two row pairs closed in this session, one minted): queue row "Finish the flake-walk nightly walk: selftest, module, SigNoz rules, runbook, first live verdict" in `TODO_LIST.md` with its library entry in `docs/todo/pipeline.md`; both cite section f.1 and carry the checklist of items 1 to 13 above.
- Deliberately not harvested: items 14 to 27. They are either steps of the row above (14, 15, 16), conditional on it (17, 25, 27), owner work (20), or already covered by open rows (18 is the queue's "Run a dedicated unharvested-§f-report sweep"; 22 and 23 belong to the storm and harness rows in `docs/todo/pipeline.md` and `docs/todo/stability.md`). Item 19 is applied in this batch.
- Not touched: the NOW block (owner-ranked).
