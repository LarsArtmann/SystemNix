# hardware-identity's two capacity sources now report kB, unrounded, as `mem_total_kb` and `disk_capacity_kb`: on master and verified, not pushed; full status a to g with what was forgotten, what could have been better and what is still open

**Scope.** Written at 17:50 on 2026-12-30, by the interactive session on
`hwid` across the fleet, at the end of the second part of its task (the
owner's `fix!` after the `ram_gb:7` question), on the owner's prompt (a full
status with sections a to g, up to fifty next items, up to three questions,
then wait). Pins: SystemNix `ca1cec5cd`, hardware-identity `a44ec3c`. I read
`fix!` as the go-ahead for both renames; the owner's answer to my question
"both renames?" was lost in the session's compaction.

**Verified here** (each by a command run in this session; the logs are under
`~/.cache/hwid-tv/`, a directory outside every backup):

- The rename is on hardware-identity master: 35 files, carried by the
  auto-commit daemon as nine `chore: auto-commit` commits (`98cb36f` to
  `d6a22c7`, 17:06 to 17:08), tree clean at `a44ec3c`.
- A 13-step script on a detached worktree whose 35 files were compared
  byte for byte with the landed ones (`cmp`, 35 compared, the one
  difference being the other session's import hunk in
  `src/collect_deep.rs`): `cargo fmt`, the Go registry table and
  `docs/SOURCES.md` regenerated, the SDK parity golden re-frozen,
  `cargo test --workspace` pure, with `--features collector` and with
  `--all-features` (301 passed, 0 failed), `cargo clippy --workspace
  --all-targets --all-features -- -D warnings`, `cargo doc`, `cargo fmt
  --check`, `cd sdk/go && go vet ./... && go test ./...` (two `ok`),
  `cargo run --features collector --bin hwid` and `-- --dry-run`. Every
  step rc 0 (unit `hwid-rename-verify5`, summary `ALL STEPS GREEN`,
  17:01).
- On the main tree at `d6a22c7`: `cargo test -q --workspace
  --all-features`, 301 passed, rc 0. On `a44ec3c`: `markdownlint
  '**/*.md'` in `nix develop`, rc 0 (run at 17:44 while this report was
  written). `dprint check` over the whole worktree, rc 0 (17:00).
- The rebuilt CLI on evo-x2 prints `mem_total_kb:129963376`,
  `disk_capacity_kb:1953514584` and `disk_capacity_kb:976762584`.
  `/proc/meminfo` here reads `MemTotal: 129963376 kB`.
- The old bucket values, read with the live 0.7.0 before writing the
  CHANGELOG: evo-x2 `ram_gb:123`, `disk_capacity_gb:1863` and `931`;
  broadwell `ram_gb:7`, `disk_capacity_gb:465` (`MemTotal: 8007472 kB`,
  `sda` 976773168 sectors).
- The keyed test vector: `openssl dgst -sha256 -mac hmac` over
  `ram_gb:32` reproduced the frozen `e746aebf7b42120a243144a06d5d0d7c`
  before the same command over `mem_total_kb:32` gave the new
  `0008edd570d70bbcd8a9016f478031c2`, which equals what the crate
  prints. The Go example's new fingerprint `79f7bb7f4d816b9f` equals the
  Rust blend of the same three pairs.
- The SystemNix half of this task (the `hwid` carry to the television) is
  live: the four daemon commits of the night (`ddd5c969a`, `29b937807`,
  `0581dfaf5`, `4738a1049`) are ancestors of generation 1101's revision
  `434a65009` (`git merge-base --is-ancestor`, four of four). The 06:43
  report's "deploy pending" is superseded by this line.

**NOT verified here:**

- The MSRV 1.86 battery and the whole `nix run .#verify` gate (it adds
  `cargo machete` and the wasm32 check of the ui leaf); I ran my own
  script instead.
- The fuzz crate compiles: three of its targets were touched (two by my
  blanket rename, one is the other session's new `matching.rs` where I
  renamed one literal). It is a separate crate and was never built.
- `lychee`, and the live cross-language check that needs
  `HWID_TEST_BINARY`.
- The macOS arm of the collector (`hw.memsize` divided by 1024): changed,
  never executed; no macOS machine is reachable from here.
- The new binary on broadwell, rpi3-dns and the television (they run
  0.7.0 until the input floats); kaby (off) and the MacBook (its sshd
  refuses evo-x2's key) were not read at all.
- The television at all: it did not answer one ping at 17:44.
- SystemNix's `nix flake check --no-build` and the evo-x2 toplevel eval
  (open since the 06:43 report).

## a) FULLY DONE

| What                                                                                                                                                                                                                                                                                                                              | Evidence                                                                                                                              |
| --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| `ram_gb` is `mem_total_kb`: Linux emits `MemTotal` as printed, macOS `hw.memsize` / 1024; no rounding                                                                                                                                                                                                                             | `src/collect_peripheral.rs`, `src/registry.rs`, CHANGELOG `Unreleased`, `Changed`                                                     |
| `disk_capacity_gb` is `disk_capacity_kb`: the sysfs `size`, 512-byte sectors halved                                                                                                                                                                                                                                               | `src/collect_deep.rs`, the disk test `capacity_kb_and_virtual_skip` (250069680 sectors read `125034840`, 1953525168 read `976762584`) |
| Both stay Volatile (0.5); `Syntax::GibCount` is `Syntax::KbCount` (`SyntaxKbCount` in Go, `kb_count` on the golden wire, expected text `a whole number of kB (1024-byte units)`)                                                                                                                                                  | `src/registry.rs`, `sdk/go/hardwareidentity/registry_table.go` regenerated                                                            |
| Every sync point of the repo's checklist: read-site inventory (four rows), crate doc table, `docs/THREAT_MODEL.md`, `docs/matching.md`, `docs/CHURN_PLAYBOOK.md`, `docs/SOURCES.md`, `README.md`, `AGENTS.md`, Go SDK, tests, examples, benches, fuzz targets                                                                     | `rg` over the tree finds the old names in history files only (status, research, planning reports, `TODO_LIST.md`, `CHANGELOG.md`)     |
| Reviewed re-freezes, the algorithms untouched: `GOLDEN_DIGESTS` `realistic`, `ALL_VOLATILE_DIGEST`, `REFERENCE_DIGEST`, `REF_DISK_SWAP_DIGEST`, `REF_VOLATILE_DIGEST`, the keyed vector, the Go example's fingerprint, `tests/fixtures/sdk_golden.json`; old and new values in `src/tests/blend.rs` comments and in the CHANGELOG | `src/tests/blend.rs`, 301 tests green                                                                                                 |
| The CHANGELOG entry under `Unreleased`, `Changed`, with the re-baseline note for consumers                                                                                                                                                                                                                                        | `CHANGELOG.md`                                                                                                                        |
| Re-applied on top of the other session's 27 files (new source `root_fs_uuid`, `docs/matching.md`, a fuzz target) and landed in one `git apply`                                                                                                                                                                                    | worktree `7bb6569` plus the patch equals the landed files                                                                             |
| My four worktrees removed (three in hardware-identity, one in SystemNix)                                                                                                                                                                                                                                                          | `git worktree list` in both repos                                                                                                     |
| The SystemNix change of the night is live in generation 1101 (fleet check prints `PENDING` while the lock pins `59f1ec4dcb`; the hand-installed file on the set is left alone)                                                                                                                                                    | the ancestor check above                                                                                                              |

## b) PARTIALLY DONE

- The hardware-identity merge gate: my script's 13 steps ran green; the
  gate's own legs that my script does not have (the MSRV battery,
  `cargo machete`, the wasm32 check) and the fuzz crate did not run
  (named above).
- The macOS arm: written, not executed.
- `README.md` of hardware-identity: one line of an older excerpt
  (`sources (94)`, 2026-10) now reads `mem_total_kb:129963376`; the
  excerpt was not regenerated from the current binary (95 sources with
  the other session's `root_fs_uuid`).
- The television: `hwid` 0.7.0 is installed there by hand
  (`/var/lib/webosbrew/systemnix/hwid`, read four times at 03:05,
  fingerprint `b282420d19431298d1f61b4c5a82cfbe`); the tree carries the
  armv7l static output and the hook's replace-only carry, but
  `hwid-armv7l-static` exists only on the unpushed master, so the lock
  evaluates `hwidArmv7lStatic = null` and the fleet check stays at
  `PENDING`. The set did not answer ssh at 14:4x and no ping at 17:44;
  nothing was re-read on it.
- broadwell's composite is not stable: four values within minutes on
  2026-12-30 (`b64f667b…` at 12-29, `8a6bd213…`, `a75edafd…`,
  `aac7b872…` at 14:1x to 14:3x). Reported in chat at the time; never
  diagnosed.
- The television hook's browser step: found failing at 03:02 (the tree
  pins WebOS Chromium 1.1.39, the set has 1.1.38; the bare-path
  `appInstallService` call answers nothing; a 118 MB copy stays on the
  set's 422 MB partition). In the last three hours 18 of 18 runs ended
  `Finished` with the line `the television does not answer (switched off,
  or its network is down): nothing to compare`, which says only that the
  set was not reached; the failure is neither fixed nor re-observed.

## c) NOT STARTED

- Pushing hardware-identity master (the owner's hand; local master is
  far ahead of `origin/master`), then floating SystemNix's input.
- monitor365: its crate bump, and the two places that still name the old
  source (`docs/architecture/data-model.md:163` and the conventions list
  in `docs/conventions/critical-rules.md`; its `ram_gb` in
  `crates/server/tests/event_upload_contract.rs` is the event JSON field
  of the agent, not this source).
- Diagnosing broadwell's composite drift.
- SystemNix bookkeeping of the hwid-on-TV work, open since 06:43:
  CHANGELOG entry, todo rows for the browser install failure (library
  `docs/todo/desktop.md` and the queue), formatter verdict on the changed
  nix files, whole `nix flake check --no-build`, evo-x2 toplevel eval.
- The two owner decisions of the morning: how the browser should be
  installed on the set, and whether the set's fingerprint becomes a
  pinned value.
- Reading `/tmp/systemnix-install.log` on the set (kept by the apply).

## d) TOTALLY FUCKED UP!

Nothing broke and nothing was lost; these are my own defects of this
session part, in the order in which they happened.

1. **A worktree at the wrong depth.** The `crates/ui` member reaches
   `../monitor365-ui-sdk` by relative path, so the first verification run
   failed all 13 steps in 0 s, and the documented generator command
   (`cargo run --example dump_registry_go > sdk/go/…/registry_table.go`)
   emptied that tracked file in the worktree before cargo failed. I then
   typed `git checkout -- <file>`, which the hook refused (rightly). Fixed
   with a symlink beside the worktree and a new run. The command in
   `AGENTS.md` truncates a tracked file whenever the generator fails: it
   belongs in section e.
2. **A blanket rename through frozen goldens.** My token replacement hit
   the byte-identity fixtures in `src/tests/blend.rs` before I had asked
   which fixtures hold the old name; three digest pins failed and I found
   it by running the tests, not by plan. The repair was right (two
   independent measures per value, a known-value check each time), the
   order was not.
3. **Two more goldens found by failure, not by plan:** the keyed vector
   and the Go example's fingerprint.
4. **A bug in my own verify script:** `$OUT` inside a single-quoted
   `bash -c` expanded to nothing, so two steps wrote to `/` and failed;
   one full extra run. `bash -n` cannot see that; one step run by hand
   before the unit would have.
5. **Verified a stale base twice.** The worktree stood at `a6143ac`
   while the other session moved master by 27 files; I noticed at landing
   time, after two whole verification cycles on bytes that could not be
   landed. The two scripted halves made the re-apply two commands, which
   is what saved the hour.
6. **An overclaim in my final message.** I listed markdownlint among the
   checks on the landed bytes; it had run on the first base only. It ran
   on `a44ec3c` at 17:44, rc 0, while this report was being written. In
   the same message I wrote "15 steps"; the script has 13.
7. **No attribution in history.** One logical change is nine footless
   `chore: auto-commit` commits; the CHANGELOG entry is its only record.

## e) WHAT WE SHOULD IMPROVE

1. **What did I forget?** The broadwell drift after naming it; the macOS
   arm with no machine to run it; the MSRV battery and the whole gate; the
   fuzz crate; the README excerpt; the `HWID_TEST_BINARY` check. And the
   assumption: `fix!` taken as "both renames" without writing that down
   at the start.
2. **What is stupid that we do anyway?** Generated files are written by
   redirect into the tracked path, so a failing generator empties them
   (the documented command does it). A workspace member depends on a
   sibling checkout by relative path, so no worktree builds unless it is
   placed or linked beside it, and `AGENTS.md` of hardware-identity does
   not say so. The daemon splits one change into heuristic commits with
   no message.
3. **What could I have done better?** Grep for the old name in fixtures
   and goldens before editing; read master's HEAD immediately before each
   verification cycle; write generated outputs to a temporary file and
   move it into place on success; run the repo's own `nix run .#verify`
   once instead of a private script that lacks four of its legs.
4. **What can I still improve?** The items in f: the gate's missing legs,
   a meminfo parser test with a directory parameter (the present test
   checks presence only), numeric order for `disk_capacity_kb` values
   (they sort as strings today: `1953514584` before `976762584`), the
   macOS read, the release.
5. **Did I lie?** No statement of this part was false when I checked it
   again, except the markdownlint claim (d.6), which was true of another
   tree. One number is inherited, not measured: "the bucket went 124 to
   123 in December", from `TODO_LIST.md:51` of hardware-identity; the
   60048 kB below the 124 GiB boundary is my arithmetic on today's
   `MemTotal`.
6. **How can we be less stupid?** The three fixes in e.2, and one habit:
   the first command of a verification cycle is `git rev-parse HEAD` in
   the main tree.
7. **Ghost systems?** None found. The armv7l static output is staged, not
   ghost: declared, built once, waiting for the push and the float. Until
   then the television's `hwid` has two sources of truth, the tree and the
   hand-installed file, by design (replace-only).
8. **Scope creep?** Little. I renamed sample strings in the other
   session's two new files (`fuzz/fuzz_targets/matching.rs`,
   `docs/matching.md`) because a registered name must not survive under
   its old spelling; that is part of the rename, not beside it.
9. **Did we remove something useful?** The bucket hid sub-GiB kernel
   drift; that was its only use, and it also hid 60 MiB moves under a
   boundary. Removed by the owner's decision, recorded in the CHANGELOG.
10. **Split brains?** None new. The old one is cross-repo: monitor365's
    documents name `ram_gb` until its bump. The six in-repo places that
    name a source are checklist-driven and were all moved.
11. **Tests?** Strong where they exist: the goldens caught my rename in
    four places. Weak on the Linux memory read: no test pins that
    `MemTotal` passes through unrounded, because the collector reads the
    real file. A directory-parameterized test like the disk one would.
12. **Inherited claims re-verified?** The old bucket values were read
    live on two machines; the old keyed vector was reproduced before the
    new one was derived; the empty-set digest was checked against its
    constant before the new digests were trusted. The "124 to 123" figure
    was not re-measured (e.5).

## f) Up to 50 things to get done next

Ranked by impact. Not harvested into `TODO_LIST.md` in this turn, on
purpose: the owner's instruction was to report and wait. Each row names
the surface it belongs to.

1. Push hardware-identity master (owner). Everything about the television
   waits on it.
2. Run the whole gate once on master: `nix run .#verify` (MSRV battery,
   `cargo machete`, wasm32 check).
3. Compile the fuzz crate once (three targets touched).
4. `HWID_TEST_BINARY=$(nix build --no-link --print-out-paths .#hwid)/bin/hwid go test ./...` from `sdk/go`.
5. Run the new CLI once on the MacBook (owner deploys darwin); check
   `mem_total_kb` equals `sysctl -n hw.memsize` divided by 1024.
6. Float SystemNix's `hardware-identity` input to the pushed rev
   (`nix flake update hardware-identity`; `--update-input` is a silent
   no-op on this nix), rebuild `nix build .#television`, read that
   `share/television/hwid` has no `INTERP` (`readelf -l`).
7. With the set on: let the hook carry the file, then read the two new
   lines and the fingerprint on the set.
8. monitor365: bump the crate, move the two documents, write its
   re-baseline note.
9. Diagnose broadwell's composite drift: two `--json` reads a minute
   apart and a diff of the sources; then decide what consumers store.
10. Check that the browser-history agent, the other `hwid` consumer named
    in hardware-identity's `AGENTS.md`, reads only the fingerprint line.
11. SystemNix CHANGELOG entry for `hwid` on the television (live since
    generation 1101).
12. SystemNix todo rows for the browser install failure, library
    `docs/todo/desktop.md` and the queue.
13. Formatter verdict on the nix files of that work (`nix fmt -- <paths>
    --fail-on-change`), on a quiet tree.
14. Whole `nix flake check --no-build` and the evo-x2 toplevel eval.
15. Read `/tmp/systemnix-install.log` on the set.
16. Make the hook stop copying the ipk once a version has failed (118 MB
    on a 422 MB partition, every run).
17. hardware-identity `AGENTS.md`: say that a worktree must sit beside
    `../monitor365-ui-sdk`, and change the three generator commands to
    write a temporary file and move it.
18. Add a directory-parameterized meminfo test (`MemTotal` passthrough;
    missing or junk yields nothing).
19. Sort `disk_capacity_kb` values numerically before emitting.
20. Regenerate the README excerpt from the current binary.
21. A release when the owner decides: version bump and tag per the family
    runbook; the CHANGELOG section is written.
22. Use realistic sample values in the tests and examples (they read
    `mem_total_kb:32` today; legal, odd to read).
23. Re-read `hwid` on rpi3-dns and broadwell after the float; kaby and
    the MacBook when reachable.
24. Decide whether the fleet check's `PENDING` should page after N days
    (it has been pending since 2026-12-29).
25. Give the auto-commit daemon's batches a message when a change spans
    more than a handful of files: take the daemon-pause lease and commit
    by hand (mine to apply next time; not done here).
26. Delete `~/.cache/hwid-tv/monitor365-ui-sdk` (a symlink of mine) when
    the cache directory is cleared.
27. Read the broadwell fingerprint question together with 9: whether the
    stable-subset fingerprint is the better thing to register.
28. A guard in hardware-identity that fails when a source rename leaves
    its old spelling in a living document (the checklist is manual today).
29. Pin the set's fingerprint as a value the hook reports `DIFF` on
    (owner decision).
30. The browser install path on the set (owner decision; question 3).

## g) Questions I cannot answer myself

1. May hardware-identity master be pushed now? It is local only, and
   item 1 of f is yours.
2. broadwell's composite moved four times within minutes while nothing
   was done to the machine. Should I first find which source moves (two
   reads and a diff), or do you already want consumers to register the
   stable-subset fingerprint on such machines?
3. The television's browser: install 1.1.39 through the Homebrew
   Channel's form (`file://`, `/media/developer/apps`), or stop
   installing until the set's reply can be read on a terminal of the set?
