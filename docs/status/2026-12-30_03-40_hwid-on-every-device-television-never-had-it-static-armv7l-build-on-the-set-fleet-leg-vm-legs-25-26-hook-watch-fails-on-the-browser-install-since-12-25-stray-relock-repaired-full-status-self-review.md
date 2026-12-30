# hwid on every device: the television never had it; it has it now (a static armv7l build on the set), the tree carries it from the first deploy of a floated lock, and the hook watch has failed on every run since 2026-12-25 on the browser install

> **Superseded by** the report of 06:43 (`2026-12-30_06-43_hwid-on-every-device-full-status-a-to-g-…md`), written on the owner's prompt for a full status. This file is kept as the record of 03:40; it named two pieces as done that were not written (the SystemNix `CHANGELOG.md` entry, the todo rows of the browser install failure), corrected in place at 06:50. Its broadwell row quotes one composite fingerprint as the machine's; that number changes with the Wi-Fi's random scan address (the report of 06:43, section c, 9).

- **Timestamp:** 2026-12-30 03:40 CET
- **Repository:** `/home/lars/projects/SystemNix` at `4ed9a8519` (every edit of this session is committed by the auto-commit daemon); `hardware-identity` at `9bec079` (master 76 commits ahead of `origin/master`, not pushed: the owner's hand)
- **Request:** "Did we install hardware-identity on all my devices including the TV?" then "Break this down into multiple actionable steps ... Execute and Verify them one step at a time. Repeat until done."
- **Overall state:** The answer was no: the television was the one machine without `hwid`, and no build of it could run there. The gap is closed on the set (a static armv7l binary runs there and prints a stable fingerprint) and in the tree (the input gained the package, the television package carries it, the apply puts it there, two VM legs and a fleet leg pin it). The durable path waits on two owner steps: push `hardware-identity` master, then float the input. A live failure outside this task was found and is queued: `television-hook.service` fails every run since 2026-12-25 on the install step of WebOS Chromium 1.1.39.

## The answer, device by device (read live on 2026-12-29 and 30)

| Device     | `hwid`                                              | Read                                                                                                                                                               |
| ---------- | --------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| evo-x2     | live                                                | `/run/current-system/sw/bin/hwid` is `ivhi5gdvg…-hwid-0.7.0`; fingerprint `a14b8aacc8a1c6902b23fdca8bc45557`; `ethtool` absent, so `mac_permanent` is skipped      |
| broadwell  | live                                                | the same package; fingerprint as root `b64f667bda22986e3cec0681037c712b`; `ethtool` present                                                                        |
| rpi3-dns   | live                                                | `jarqh4i04…-hwid-0.7.0`; fingerprint `26ad89a1f5f836df932769572c2d8091`; `ethtool` absent                                                                          |
| kaby       | declared (`systems/kaby-modules.nix`), not readable | the machine is off (`No route to host`)                                                                                                                            |
| MacBook    | declared (`lib/lars-packages.nix`), not readable    | sshd answers, the key of evo-x2 is refused for `lars` and `larsartmann`; the owner deploys darwin                                                                  |
| television | **was not installed; is since 2026-12-30 01:47**    | `/var/lib/webosbrew/systemnix/hwid`, a static musl build for armv7l; `fingerprint: b282420d19431298d1f61b4c5a82cfbe`, the same line from two builds, at four reads |

The television runs webOS 6.5.3 (kernel 4.4.84, glibc 2.28, armv7l, no Nix, `/` read-only, 422 MB writable under `/var`): the flake of hardware-identity built for x86_64-linux, aarch64-linux and aarch64-darwin alone, and a glibc binary of the store cannot run there. The status report of 2026-12-21 (`2026-12-21_00-14_hwid-live-on-evo-x2-…`) did not mention the set.

## Retrospective

### What I forgot

1. That SystemNix evaluates its **locked** input, not the checkout beside it: the lock pins `hardware-identity` at `59f1ec4dcb` (2026-12-09), so the tree carries no hwid to the set until the owner pushes master and the input floats. I had written the fleet leg as a strict failure before seeing it, which would have turned a check of the shared tree red for everyone; it reads `PENDING` now, a line that names the two owner steps.
2. That my first design made the apply **remove** a file the tree does not carry. In the window before the float that is every hand-installed hwid on the set; the apply replaces and never removes, and names what it keeps.
3. That the tests import the hook module with `{ }`: the module reads `inputs` since this session, so both tests hand it over at the import (the shape `tests/test-nix-email.nix` uses through `specialArgs`). The VM test found it as `function called without required argument 'inputs'`.
4. That the real `television-apply` installs the second browser before it compares anything: my end-to-end run on the set died in that step (section c) and never printed its hwid lines. The proof of the hwid path on the real set is the binary's own run there; the path itself is proven in the VM.

### What could have been done better

1. `readelf -l … | grep INTERP` before calling a cross build static: the first build of 2026-12-29 (58 minutes) was a **dynamic** musl binary asking for its loader in the store. nixpkgs' cargo hook links `+crt-static` only when the platform carries `isStatic = true`, the switch `pkgsStatic` sets; `pkgsStatic` itself exists for x86_64 and aarch64 alone.
2. A derivation gives no list of its inputs to a pure evaluation on this nix (`inputDrvs` is gone from the value), and `hasAttr` takes a string without context: the fleet leg cost three re-runs before it became what it should have been from the start, the build-time proof leg 4 already uses (`test -e <a derivation that reads the package's link>`).
3. The chain that re-locked the shared tree (section d): a subshell per directory, or a script file, never `;` after `&&`.

### What could still be improved

1. The set's fingerprint as a **pin**: the hook watch prints it as a note; a `DIFF` when it moves would notice a replaced set the way `host-key.sha256` notices a replaced SSH key (owner decision, section g).
2. `ethtool` on evo-x2 and rpi3-dns, so `mac_permanent` is read on every Linux host as it is on broadwell.
3. The install step of the second browser against the real set (queued below).

## a) FULLY DONE

1. **The input builds the tool for the set.** `hardware-identity/flake.nix`: `packages.<system>.hwid-armv7l-static` on the Linux build systems, the same `hwidPackage` derivation over a cross `rustPlatform` of `armv7l-unknown-linux-musleabihf` with `isStatic = true` (`nix build .#hwid-armv7l-static` there). Built twice on this box: `bqxx2p2h…` (under nixpkgs `08188e72`, with the input's own two inputs overridden because its locked nixpkgs was not in the store under the storm) and `367zl4kzd…` (under the tree's nixpkgs `c4761e97`, through a detached worktree of the repository): ELF32, ARM, `EXEC`, two `LOAD` segments, no interpreter, no dynamic section, no store path inside; 1,215,308 bytes. The first build without `isStatic` is kept as the lesson in the flake's comment and in that repository's `AGENTS.md`.
2. **The tool runs on the set.** Copied by the apply's own method (`cat > file` over ssh, mode 755) to `/var/lib/webosbrew/systemnix/hwid`. Both builds print `fingerprint: b282420d19431298d1f61b4c5a82cfbe` there as root: twelve sources (the eMMC serial, the Wi-Fi address of `wlan0`, the dbus machine-id, the SoC's model and two `compatible` lines, the CPU, the input and NIC inventories, `wifi_phy`, 1 GB of RAM, 7 GB of disk), no gap. The set now carries the bytes the tree carries (`367zl4kzd…`, sha256 `2a0cd11a…`), so the first generation that carries the package finds the file equal. The JSON of the run: `~/.cache/hwid-tv/tv-hwid.json`.
3. **The tree carries it to the set.** `pkgs/television.nix` takes `hwidArmv7lStatic` (the three call sites name it: the package, the two apps, the module of the hook watch), links it into the share as `hwid`, and its install check refuses a file that is not an ELF of a 32-bit ARM machine (bytes 18 and 19). `pkgs/television/apply.sh`: the fact `hwid` (the file's hash on the set, `none` when absent) and `arch`; the apply writes the file where the tree carries one and leaves it alone otherwise (`note hwid the tree carries none; the set keeps its file (…)`); the compare `ok hwid` or a `DIFF`; on an armv7l set alone it runs the tool (`note hwid the set says fingerprint: …`; a tool that does not start is a `DIFF` with the kernel's words), on another machine `not run: the set is x86_64 and the tool is built for armv7l`.
4. **The proofs.** `tests/test-television-hook-vm.nix`: legs 25 and 26 (a build of the package with a file of the tool's shape; a set without the file, a stale one, the apply, the hash and the mode on the stand-in, a second apply that changes nothing, and a build that carries none naming and keeping the file). `tests/test-hardware-identity-config.nix`: the television leg, `PENDING` while the input of the lock carries no such output, and otherwise a derivation that reads the package's link after the build. `tests/default.nix` hands `inputs` to the VM test; both tests hand it to the module at the import.
5. **Verified on the final files, in a detached worktree (`~/.cache/hwid-tv/wt`) under transient units** (`hwid-tv-verify2`, `hwid-tv-verify3`; logs kept there):
   - `nix build .#television` with the input overridden to the worktree of hardware-identity: rc 0, `07vi9ir1…-television-1.0.0`, `share/television/hwid` resolves to `367zl4kzd…/bin/hwid`;
   - `checks.x86_64-linux.hardware-identity-config` with the override: rc 0, `8 cases OK of 8`, `hwid-on-the-television-package` built; on the lock alone: rc 0, `8 cases OK, 1 pending (named above) of 9`;
   - `checks.x86_64-linux.television-hook`: rc 0;
   - `checks.x86_64-linux.television-hook-vm`: rc 0 in 7 min 38 s, 26 subtests finished, none failed.
6. **The docs.** [lg-tv.md](../services/lg-tv.md) ("The fingerprint of the set"): the row of the table, the section with the facts of the real run; [pkgs/television/README.md](../../pkgs/television/README.md) (the row, "The hwid of the set", the undo); [DOMAIN_LANGUAGE.md](../DOMAIN_LANGUAGE.md) (the term "Fingerprint of the set"; the table of the television realigned, the file was unformatted before this session); `FEATURES.md` (the row and the stamp); the SystemNix `CHANGELOG.md` entry is **not written** (open at 06:43); [AGENTS.md](../../AGENTS.md) (the lesson of the stray re-lock). In `hardware-identity`: `CHANGELOG.md`, `README.md` (the CLI block), `AGENTS.md` (the paragraph on the static output and `isStatic`).

## b) PARTIALLY DONE

1. **The durable path of the set waits on the owner.** `hardware-identity` master is 76 commits ahead of `origin/master` and holds the new output; SystemNix's lock names the input at `59f1ec4dcb` (2026-12-09). Steps: push master; float the input (`nix flake update hardware-identity` in a detached worktree, both files into the main tree in one batch); deploy. From that generation on, the hook watch prints `note hwid the set says fingerprint: …` at every run. Until then the set runs the hand-installed file, byte-identical to what the generation will carry, and the fleet check names the state as its `PENDING` line.
2. **The end-to-end run of the apply on the set stopped before its hwid lines** (section c, 3): the binary's run on the set and the VM legs are the proof of this change; the apply's `ok hwid` line on the real set is read at the first run after the float.

## c) NOT STARTED

1. **kaby** is off and the **MacBook** refuses the key of evo-x2: both declare the package (`tests/test-hardware-identity-config.nix` reads it from their evaluated configurations); the read on the machines is the owner's (`hwid` on a shell of each).
2. **`ethtool` on evo-x2 and rpi3-dns** (the `mac_permanent` source).
3. **A live failure found on the way: the hook watch fails on every run since 2026-12-25.** The pin of WebOS Chromium moved to 1.1.39 on 2026-12-25 (`fd9635f57`); the set has 1.1.38. Every run of `television-hook.service` that applies prints `DIFF browser2 version television: 1.1.38, tree: 1.1.39: the watch installs the pinned package`, copies the 118 MB ipk to `/media/developer/systemnix-chromium.ipk`, asks `luna://com.webos.appInstallService/dev/install` with the bare path, reads no answer (`luna-send ended with 0`, an empty reply), waits 90 s and fails: `WebOS Chromium 1.1.39 was not installed`, `Main process exited, code=exited, status=1/FAILURE`. The copy stays on the 422 MB partition of the set until the next run (one removed by hand on 2026-12-30 03:05, 431 MB free after). My own run of the tree's apply at 03:02 ended on the same step. **Not queued** at 06:43: the row in `docs/todo/desktop.md` and its queue one-liner are open work (the report of 06:43, sections c and f).

## d) TOTALLY FUCKED UP!

1. **A re-lock meant for a scratch copy re-locked the shared tree (2026-12-30 02:19).** `git clone --local … && cd … && …; nix flake lock --override-input nixpkgs …`: the clone died on `Invalid cross-device link`, the chain stopped, the `;` went on, and the root nixpkgs of `flake.lock` went from `c4761e97` back to `08188e72`; the daemon committed it within a minute (`c581b478a`). Read with `git diff HEAD -- flake.lock` (three lines, mine alone), the content of the last good lock (`a505ab2a6`) was written back and the daemon carried it (`32efe0f5c`, 02:26). Seven minutes in which an evaluation of the tree would have read the older nixpkgs beside a lock built for the newer one. Lesson in `AGENTS.md`.
2. **The first "static" build was not static** (58 minutes; found by `readelf -l` before anything left for the set).
3. **The failed apply left 118 MB on the set's small partition** (removed; the step itself is the queued defect, the watch leaves the same copy at every run).
4. **Three re-runs of the fleet leg** on two defects of my own test code (a pending case has no `ok`; `inputDrvs`, then a string with context as an attribute name).
5. **This report ran ahead of the work**: it listed the changelog entry and the todo rows as done while neither existed (corrected in place at 06:50; the report of 06:43 supersedes it).

## e) WHAT WE SHOULD IMPROVE

1. A consumer that reads a flake input's package which that input may not carry yet (a lock older than the output) reads `PENDING` and names the two steps, never a silent `null`: the tri-state of `tests/test-hardware-identity-config.nix` is the shape.
2. A file a script puts on a machine it does not own is replaced, never removed, when the tree stops naming it: the tree's own age is not the machine's state.
3. A cross build is read with `readelf -l` for `INTERP` before the word static is written anywhere.
4. Every command that changes directory does so in a subshell of its own.

## f) Up to 50 things we should get done next

1. Owner: push `hardware-identity` master (76 commits ahead; the static output among them).
2. Then: float the input in a detached worktree, both files into the main tree in one batch; the fleet leg turns from `PENDING` to the build-time proof on its own.
3. Deploy evo-x2; read the first run of `television-hook.service` for `note hwid the set says fingerprint: b282420d…` (once the browser install below lets a run get that far).
4. The browser install of the hook watch: read the install service's answer on the set (queued row).
5. Owner: `hwid` on kaby (when it runs) and on the MacBook, and compare with the rows of `docs/status/2026-12-21_00-14_…`.
6. `ethtool` on evo-x2 and rpi3-dns for `mac_permanent`.
7. Decision: the fingerprint of the set as a pin of the tree (a `DIFF` when it moves).
8. The rows of `docs/todo/desktop.md` around the browser of the set name a failed install that removes its copy: fold the finding of this report into that work.

## g) Questions I cannot answer myself (up to 3)

1. May `hardware-identity` master be pushed now (76 commits of several sessions), so the input can float and the generation carries the tool to the set?
2. Shall the fingerprint of the television become a value the tree pins (a `DIFF` of the hook watch when it moves), as its SSH host key is?
3. For the browser install: is the Homebrew Channel's own form for a package on the set (`file://` before the path, or the package under `/media/developer/apps`) the one to try first, or should the watch stop installing the browser (the version a note again) until that is read on a terminal of the set?
