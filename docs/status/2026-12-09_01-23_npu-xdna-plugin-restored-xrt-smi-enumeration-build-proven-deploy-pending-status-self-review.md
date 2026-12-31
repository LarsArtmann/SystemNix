# Status Report: NPU visible to `xrt-smi` again (XDNA plugin restored), in tree, deploy pending, self-review

**Date:** 2026-12-09 01:23 CET · **Host:** evo-x2 · **Scope:** one session, two questions from the owner (`rocminfo` on AMD; why `xrt-smi examine` shows no NPU) and one order ("now fix/add") · **HEAD at report time:** `26cc75c77`

## Scope line: what this report verified, and what it did not

VERIFIED in this session, each by a command run in it:

| #  | Claim                                                                                                                                                                              | Evidence                                                                                                                                    |
| -- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- |
| 1  | `xrt-smi` on the system PATH reported `0 devices found`                                                                                                                            | `xrt-smi examine` at about 00:05, kernel 7.3.6, XRT 2.21.0                                                                                  |
| 2  | The kernel side was present: driver loaded, firmware loaded, `/dev/accel/accel0` = `root:video 0660`, owner in `video`                                                             | `lsmod`, `ls -l /dev/accel`, `id`, boot journal of 2026-02-12 14:41                                                                         |
| 3  | The installed XRT (`162mh3w7…-xrt-202610.2.21.21`) had no `libxrt_driver_xdna.so`                                                                                                  | `find` over the store path                                                                                                                  |
| 4  | `platforms/nixos/hardware/amd-npu.nix` set `package` to bare XRT; upstream's option text is "the XRT package with AMDXDNA plugin"                                                  | `git log` (since `c1c033dd7`, 2026-10-03) and `parts/nixos-module.nix` of the input                                                         |
| 5  | The input's plugin recipe cannot fetch: tag `202610.2.21.21` does not exist in `amd/xdna-driver`; only tag `2.21.75` exists                                                        | build log `couldn't find remote ref`; `git ls-remote --tags`                                                                                |
| 6  | `xdna-driver` 2.21.75 does not compile against XRT 202610 (renamed types)                                                                                                          | plugin build log: 12 distinct errors, all type renames                                                                                      |
| 7  | XRT's release archive bundles the matching driver tree; its SHA-256 is the one GitHub publishes                                                                                    | asset digest from the GitHub API; nix accepted `sha256-SWs+Mut/…`                                                                           |
| 8  | XRT lists driver plugins from the lib dir of the shim it loaded; the wrapper's `setup.sh` resolves `XILINX_XRT` from the loader's real path; this build's shim dir is `<root>/lib` | `module_loader.cpp` (`driver_plugin_paths`, `shim_path`), `setup.sh`, `strace` of two failing variants                                      |
| 9  | The built package enumerates the NPU                                                                                                                                               | `xrt-smi examine` from `/nix/store/4rdrp917…-xrt-amdxdna-202610.2.21.21/bin/xrt-smi`: `NPU Strix Halo`, `[0000:c7:00.1]`, firmware 1.1.2.65 |
| 10 | No further kernel `xdna` error since midnight                                                                                                                                      | `journalctl -k --since 2026-12-09 00:00`: 0 ERROR lines                                                                                     |
| 11 | Everything is committed; working tree clean                                                                                                                                        | `git status --short` empty at 01:23                                                                                                         |

NOT verified, and why:

- **The package through the real system PATH.** Every proof ran the binary from its store path. The deployed shape is `/run/current-system/sw/bin/xrt-smi`, whose `bin/` and `bin/unwrapped/` are built by the system `buildEnv`. I reasoned that it resolves into the package root the same way the old one does; I did not build or run it. This is the single most important unverified claim.
- **The evo-x2 toplevel and `nix flake check` on the shared tree.** Another session was editing `modules/nixos/services/llama-chat.nix` (syntax error at line 297 at 00:26, file modified again 00:28). I built the package in a detached worktree instead and did not retry the shared tree afterwards.
- **Why the kernel driver failed with `-12` at 2026-12-08 23:58:58 and 23:59:07.** Not investigated. My own examine runs did not trigger it.
- **What process issued the driver calls at 23:58.** Not identified.
- **Whether FastFlowLM was using its own bundled XRT.** I said so in chat as an inference from the store listing; nothing was run to confirm it.
- **`rocminfo` (the first question).** I did not check whether some other package already puts it on the PATH.

## a) FULLY DONE

1. **Diagnosis of `0 devices found`.** Two layers, each able to hide the NPU on its own: the system XRT lacked the XDNA shim (config, ours), and the kernel driver failed two hardware starts with `-12` (cause unknown).
2. **`rocminfo` question answered** (explanation only): `platforms/nixos/hardware/amd-gpu.nix` is imported per host, not per CPU vendor; `rocminfo` is wired only as a graphics driver library (line 15), not as a command.
3. **Plugin derivation** in `platforms/nixos/hardware/amd-npu.nix`: built from the nix-amd-npu recipe against our `xrt-fixed`, source replaced by the XRT release archive (`xdna/xdna-driver` subtree), one gcc 16 substitution across the shim sources, plus a hard `! grep` in the patch phase.
4. **Combined package** `xrt-amdxdna`: real copy of XRT (83 MB) with the plugin linked into `lib/` and `opt/xilinx/xrt/lib/`; the builder asserts the plugin, coreutil and two executables exist.
5. **`hardware.amd-npu.package = xrt-amdxdna`.**
6. **Proof from the built package:** NPU enumerated with firmware version (row 9 above).
7. **CHANGELOG entry** added, naming the open `-12` item.
8. **Formatter** run on the one file; tree clean; worktree removed.

## b) PARTIALLY DONE

| Item                         | State                  | Missing                                                                                                                                                 |
| ---------------------------- | ---------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Fix live on the host         | in tree at `26cc75c77` | a deploy, then `xrt-smi examine` on the system PATH                                                                                                     |
| Proven in the deployed shape | store-path proof only  | system-path proof (see NOT verified)                                                                                                                    |
| Docs                         | CHANGELOG only         | no runbook line in `docs/services/`; `FEATURES.md:306` still shows "AMD NPU (XDNA) ✅" without a note that `xrt-smi` was blind 2026-10-03 to 2026-12-09 |
| `-12` kernel failure         | recorded as open       | a diagnosis                                                                                                                                             |
| Follow-up rows               | listed in section f    | not harvested into `TODO_LIST.md` / `docs/todo/ai-stack.md`: deliberately not harvested because the owner asked for a report only and then to wait      |

## c) NOT STARTED

1. Deploy and system-path verification.
2. Diagnosis of `aie2_hw_start: Allocate async events failed, ret -12`.
3. Attribution of the 23:58 driver calls.
4. Toplevel eval / `nix flake check` on the shared tree.
5. `rocminfo` on the PATH (one line in `amd-gpu.nix`, offered, not confirmed).
6. Upstream issue to `robcohen/nix-amd-npu` (dead source tag in `pkgs/xrt-plugin-amdxdna`, and `package` contract that a bare override silently breaks). Needs the source-level verification before filing; I have the evidence from rows 5 and 6 but wrote nothing.
7. An eval-time guard so this class cannot return (an assertion that the configured `hardware.amd-npu.package` contains `libxrt_driver_xdna.so.2`).
8. Regression pin for the plugin (a check that builds it when XRT moves).

## d) TOTALLY FUCKED UP!

Nothing is broken in the tree or on the host. What went badly in the session:

1. **Four broken intermediate states of `amd-npu.nix` are in history** under heuristic messages: `200e76a85` (00:28), `ae8a56b48` (00:44), `adaa17f69` (00:54), `b6d79c7f3` (01:08). The first three cannot build (dead tag, wrong hash, version mismatch). A session that checks out one of them gets a non-building NPU module. Not repaired: HEAD has moved past them and other sessions commit concurrently; rewriting is the owner's call.
2. **I reported "rc=0, built" on a package that could not run.** At the `--no-preserve=mode` step the copy dropped every executable bit; the builder had no executable check, so it passed and `xrt-smi` died with exit 126. Caught only because I ran the binary instead of trusting the exit code.
3. **One whole iteration (the `buildEnv` overlay) was doomed by design** and a second (`cp -rs`) nearly so. I had not read `setup.sh` or `module_loader.cpp` before choosing the layout. Reading them first would have saved about 20 minutes and two rebuilds.
4. **One false "still 0 devices" reading came from my own test**, which set `XILINX_XRT` to the `opt/xilinx/xrt` subdir while XRT appends that itself. I nearly concluded the merged tree was wrong.
5. **The worktree sync was fumbled three times** (reverse-apply / apply of my own patch against itself, one blocked `git checkout`). Copying the file into the throwaway worktree, which is what worked, should have been the first move.

## e) WHAT WE SHOULD IMPROVE!

1. **Read the lookup code before packaging a plugin-based program.** For XRT the rule is now known: real root, plugin in `<root>/lib`. Put it in a service doc so the next XRT bump does not rediscover it.
2. **Builders that copy files assert mode, not only existence.** `test -x` is in this one now; the pattern is general.
3. **A smoke test belongs in the check, not only in the session.** A `checks.x86_64-linux` that runs the package's `xrt-smi examine` and greps for `amdxdna` in the driver list would have been red for 66 days (enumeration itself needs the device, so the check must not require it).
4. **An eval-time assertion** on `hardware.amd-npu.package`: `libxrt_driver_xdna.so.2` present under `lib/`. The upstream option's contract ("with plugin") is not enforced anywhere.
5. **`FEATURES.md` "✅" for the NPU was not backed by a probe.** Feature rows for hardware capabilities should name the probe that last passed.
6. **Develop multi-iteration package builds in the worktree from the first edit**, not only after the shared tree breaks: the daemon commits every intermediate state within minutes.
7. **State provenance in chat answers.** "FastFlowLM uses its own bundled XRT" went out as a fact; it was an inference.
8. **The XRT copy doubles 83 MB per generation.** Acceptable for now; the cleaner shape is building the plugin inside the XRT derivation, at the cost of a full XRT rebuild.

## f) Next things to do (everything that arises from this session; 18, not padded to 50)

| #  | Task                                                                                                                                                                                                                            | Size                                                                                                                             | Blocks on                                                       |
| -- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------- |
| 1  | Deploy, then `xrt-smi examine` from `/run/current-system/sw/bin`: expect `NPU Strix Halo`; if "Could not find XRT setup script", the system-path shape differs from the store path                                              | S                                                                                                                                | shared tree evaluating again (other session's `llama-chat.nix`) |
| 2  | After deploy: `env                                                                                                                                                                                                              | grep XILINX_XRT`equals the new package's`opt/xilinx/xrt`;`readlink -f /run/current-system/sw/bin/xrt-smi` inside the new package | S                                                               |
| 3  | Diagnose the `-12` (`amdxdna_alloc_msg_buffer` → `aie2_error_async_events_alloc`): reproduce with `xrt-smi examine` and a real NPU workload on the new boot state; if it returns, check IOMMU/SWIOTLB and `iommu.passthrough=0` | M                                                                                                                                | 1                                                               |
| 4  | Identify what called the driver at 2026-12-08 23:58:58 (question 1 below)                                                                                                                                                       | S                                                                                                                                | owner                                                           |
| 5  | Toplevel eval and `nix flake check --no-build` on the shared tree once it is quiescent                                                                                                                                          | S                                                                                                                                | other session                                                   |
| 6  | Eval-time assertion: `hardware.amd-npu.package` carries `lib/libxrt_driver_xdna.so.2` and an executable `bin/xrt-smi`, with a negative leg in `scripts/negative-test-lints.sh`                                                  | S                                                                                                                                | nothing                                                         |
| 7  | Flake check that runs the package's `xrt-smi examine` on a builder and asserts `amdxdna` appears in the driver list                                                                                                             | S                                                                                                                                | nothing                                                         |
| 8  | `docs/services/`: an NPU/XRT section (lookup rule, layout, the 2026-10-03 to 2026-12-09 blind window, the `-12` class)                                                                                                          | S                                                                                                                                | nothing                                                         |
| 9  | `FEATURES.md:306`: qualify the NPU row with the probe and the blind window                                                                                                                                                      | S                                                                                                                                | 1                                                               |
| 10 | File upstream to `robcohen/nix-amd-npu`: the `xrt-plugin-amdxdna` source tag is gone and the recipe does not build; and the module's `package` option accepts a plugin-less XRT silently                                        | S                                                                                                                                | verify-before-filing pass on the current upstream tip           |
| 11 | Consider building the plugin inside the XRT derivation to drop the 83 MB copy                                                                                                                                                   | M                                                                                                                                | 7                                                               |
| 12 | `rocminfo` on the PATH: one line in `platforms/nixos/hardware/amd-gpu.nix` (`environment.systemPackages`), after `command -v rocminfo` says it is absent                                                                        | S                                                                                                                                | owner confirmation                                              |
| 13 | Harvest rows 3, 6, 7, 8, 9, 10, 11 into `TODO_LIST.md` + `docs/todo/ai-stack.md` (respecting the ratchet and pairing rules)                                                                                                     | S                                                                                                                                | owner go-ahead (question 3)                                     |
| 14 | Rewrite or annotate the four heuristic daemon commits that cannot build                                                                                                                                                         | S                                                                                                                                | owner decision                                                  |
| 15 | If FastFlowLM returns: check whether it still needs its bundled XRT now that the system one has the plugin                                                                                                                      | M                                                                                                                                | flm re-enable                                                   |
| 16 | `docs/services/fastflowlm.md` line about `xrt ENOMEM`: link it to the `-12` kernel class once row 3 is understood                                                                                                               | S                                                                                                                                | 3                                                               |
| 17 | Decide whether `XRT_LIB_DIR`-style layout assumptions should be asserted at build (the builder's two `test -e` lines do this for now)                                                                                           | S                                                                                                                                | nothing                                                         |
| 18 | Note in `docs/agents/nix-flakes.md`: XRT plugin layout rule (cross-link instead of duplicating row 8)                                                                                                                           | S                                                                                                                                | 8                                                               |

## g) Questions I cannot answer myself

1. **What did you run at 23:58:58 and 23:59:07 on 2026-12-08?** Something with a working plugin issued the driver's `get_info` ioctl twice, nine seconds apart, and both hit `-12`. Was it `flm validate`, or something else? The processes are gone, so I cannot attribute it.
2. **When should this deploy?** The tree is in the way of another session's edit right now. Do you want me to wait for a quiescent tree and fire `nix run .#deploy`, or will you fold it into your next deploy?
3. **Harvest and history:** may I add the follow-up rows from section f to `TODO_LIST.md` and `docs/todo/ai-stack.md`, and do you want the four non-building daemon commits (`200e76a85`, `ae8a56b48`, `adaa17f69`, `b6d79c7f3`) rewritten, or left as they are?
