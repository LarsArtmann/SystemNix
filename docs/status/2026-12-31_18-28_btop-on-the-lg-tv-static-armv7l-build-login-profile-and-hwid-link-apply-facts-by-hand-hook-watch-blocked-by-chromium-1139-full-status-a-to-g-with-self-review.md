# btop on the LG television: static armv7l build, login profile and hwid link (hand-installed after the apply stopped on Chromium 1.1.39), full status a to g with self-review

**Scope.** Written at 18:28 CET on 2026-12-31, by the interactive session that answered the television's standby-SSH question, then installed btop, then fixed the interactive-shell PATH after the owner's `hwid`/`btop not found` report. SystemNix at the time of writing: `4f845822d` plus the report itself (auto-commit daemon active; most edits landed as `chore: auto-commit` commits). No other repository was edited. The owner asked for a full status (a–g), up to fifty next items, up to three questions, then wait.

**Verified here** (commands run in this session; Read on the host and on the set):

- `packages.btop-armv7l-static` built: `/nix/store/4n72v7gn28ifqz34plscqpbgspr0q50g-btop-static-armv7l-unknown-linux-musleabihf-1.4.8`, binary 3,258,108 bytes, sha256 `785f5af200fc59ed108c391ba4db4f6682997d311256946d9326b4b577f7f93a`; `--version` on the set: `btop version: 1.4.8`, `Compiled with: armv7l-unknown-linux-musleabihf-g++ (16.2.0)`, `Configured with: cmake -DBTOP_STATIC=TRUE -DBTOP_GPU=OFF`.
- The first cross probe (`67d226v0…`) had `-DBTOP_GPU=ON` and printed `opendir: No such file or directory` (btop's Intel GPU probe opens `/sys/class/drm`, absent on the set) at every start; the GPU-off build prints no error and its TUI started over `ssh -tt` with `LANG=C.UTF-8` and `stty rows 24 cols 100` (33,814 bytes of screen output, no `ERROR`/`opendir`/`No UTF-8` matches; ended by the host's 4 s timeout).
- Television package built twice: `/nix/store/5qcvxyijaywpx9xp5kq603ab6j34bm1a-television-1.0.0` (before profile) and `/nix/store/izw8m263q2lbqxh2zwcf59xg1jsng45f-television-1.0.0` (after profile); install checks refuse a non-ARM ELF for hwid and btop and parse `profile`, `btop-run` and the hook under BusyBox's sh.
- `checks.x86_64-linux.television-hook`: green; `checks.x86_64-linux.television-hook-vm`: rc 0 in 456 s (latest run, subtests 20–28 finished, including 27/28 for btop and the new hwid-link/profile assertions); `checks.x86_64-linux.doc-counts`: green after re-stamping FEATURES 67→68; `nix fmt -- <changed files> --fail-on-change` after formatting changes (0 remaining changes); `dprint check` rc 0 on `docs/services/lg-tv.md`, `pkgs/television/README.md`, `FEATURES.md`; `scripts/check-doc-links.sh`: OK.
- Live `nix run .#television -- --check` on 192.168.1.10 after the hand installs: `ok profile`, `ok hwid_path`, `ok btop`, `ok btop_run`, `note hwid the set says fingerprint: b282420d19431298d1f61b4c5a82cfbe`, `note btop the set says btop version: 1.4.8`; remaining DIFF lines are the tree's hook, the hwid binary and WebOS Chromium 1.1.38→1.1.39.
- A fresh interactive login shell (`ssh -tt`, `-sh`) after `/home/root/.profile` was written: `command -v hwid btop` → `/home/root/.local/bin/hwid`, `/home/root/.local/bin/btop`; `hwid | head -n 1` → `fingerprint: b282420d19431298d1f61b4c5a82cfbe`; `btop --version` → `btop version: 1.4.8`; TUI started through the login shell (`sh -l -c "stty rows 24 cols 100; TERM=xterm-256color btop"`, 33,814 bytes, 0 error matches).
- The failed `nix run .#television` at ~17:46 stopped at `still at 1.1.38 after 90 s: luna-send ended with 0` / `WebOS Chromium 1.1.39 was not installed on 192.168.1.10` before writing any file; its `/media/developer/systemnix-chromium.ipk` copy (118,280,444 bytes) and my `/tmp/btop-test` probes were removed by hand.

## What I forgot

1. **The interactive shell is the delivering layer, and I never tested it.** Non-interactive `ssh root@… 'echo $PATH'` showed `/home/root/.local/bin`; I took that as the set's PATH and declared both `btop` and the earlier `hwid` usable. The interactive `-sh` reads `/etc/profile`, which resets PATH to `/mnt/bsppart/bsp/usr/bin:/usr/openssl-1.1/bin:/usr/sbin:/usr/bin:/sbin:/bin`. The owner ran `hwid` and `btop` and got `not found`.
2. **`btop` cannot be run by its absolute binary path as installed.** The wrapper is what sets `LANG=C.UTF-8`; running `/var/lib/webosbrew/systemnix/btop` directly (the owner's next test) prints `No UTF-8 locale detected! Use --force-utf …`. The docs sentence "that directory is in the PATH of the set" was wrong for login shells until 18:10.
3. **I ran the full apply knowing the tree was not clean on the set, without first reading the runbook's own note that the Chromium install fails every run.** `docs/services/lg-tv.md` line 153 already said the hook watch has failed every run since 2026-12-25 on this step; I read it only after my apply died on it. The apply died before its writes, so btop/hwid/profile were still hand-installed afterwards.
4. **The `hwid` install from the previous session put the file in `/var/lib/webosbrew/systemnix/` and never on PATH.** I repeated the pattern for `btop`'s parent directory (I did add a launcher, but not the profile that makes it resolvable) and did not ask "how does the owner type this command?".
5. **I formatted shared files and picked up unrelated pre-existing formatting debt.** `nix fmt` on `flake/parts/apps.nix` and `tests/test-television-hook-vm.nix` rewrote unrelated hunks (`check-on-broadwell`, `standinHostKey`, `hostKeys` list literal, `hookModule` import). They are canonical formatter changes, kept, but they are noise in files other sessions edit.
6. **I did not check the foreign evo-x2 evaluation failure until late.** `nix eval .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` is red on another session's `platforms/nixos/system/btrfs-health.nix:66` (`config.nix.storeDir` missing, committed 15:57), not on this change; my first attempt piped the error through `tail -5` and lost the message.
7. **I did not verify that `/home/root/.profile` persists across the set's reboot/standby**, only that it is written and read by a new login shell now.
8. **I did not add a unit-test leg for the new profile/package presence**, only the package's install checks and the VM legs; `tests/test-television-hook.nix` still builds the package without btop/hwid.

## What could have been done better

1. **Prove the command in the owner's door first.** After writing a launcher, test `ssh -tt` login shell (`command -v btop hwid`) before saying "installed". That one check would have caught the whole PATH defect.
2. **Make the check observe resolution, not only files.** `read_state` now hashes `profile`, `btop`, `btop_run`, `hwid_path`; a fact like `login_path` (`sh -l -c 'command -v hwid; command -v btop'`) would have surfaced the defect in `--check` itself.
3. **Check the destination's PATH at design time.** A launcher in `/home/root/.local/bin` is only half an install on webOS; the profile/`/etc/profile` contract belongs in the same change.
4. **Do not run a full apply on the set before reading its last failure and the watch journal.** Running `--check` was right; running the apply while the tree already had an unrelated DIFF was predictable loss (118 MB copy, 90 s wait) and left docs saying the apply installs files that were hand-installed.
5. **Make apply failure-isolated or reject before copying.** The order `install_browser` → writes means one optional browser update failing leaves nothing else updated and leaves the 118 MB ipk. Writing files first (or removing the copy on failure and continuing) would have made the btop/hwid/profile install happen through the script.
6. **Handle `.profile` as owned data, not a whole-file overwrite.** Today the tree writes `/home/root/.profile` verbatim; if the owner adds a line there, the next apply erases it. A marked block sourced from a tree file (or a documented ownership choice) is safer.
7. **Capture full nix eval errors to a file before tailing.** A tailed eval error hides the causal line (done wrong once today).
8. **Avoid unrelated formatting churn while the tree is shared**; if `nix fmt` rewrites unrelated hunks, note it and decide per hunk instead of letting the daemon commit blanket changes.

## What could still be improved

1. **Fix the WebOS Chromium 1.1.39 install** (`install-browser.sh` sends no `subscribe`, `luna-send` returns an empty reply; hand install on 2026-12-23 used `subscribe:true` and read status 30) and/or reorder `television-apply` so a failed optional browser update does not abort the whole apply.
2. **Add the login-shell PATH fact to `--check`** and a VM leg that runs a login shell (or `sh -l`) and reads `command -v hwid`, `command -v btop`.
3. **Deploy the tree** so the hook watch's generation carries `btop-armv7l-static`, `profile`, `btop-run` and the hwid symlink; today only the set has them, by hand, and the watch's deployed generation cannot reproduce them.
4. **Make `.profile` ownership safe** (managed block or source file) and decide whether a real existing `.profile` may be replaced.
5. **Decide whether btop themes (`share/btop/themes`, currently not shipped so only built-in Default/TTY exist) and a config should be carried**; `btop.conf` on the set was auto-created by btop.
6. **Record the pending work in the queue** (see §f note: deliberately not harvested because the owner asked for the report only and to wait).
7. **Resolve the old `hwid` binary hash difference** on the set (`2a0cd11a…` on the set, `8ae28877…` in the tree) once an apply can pass the browser step; same for hook and browser version.

## a) FULLY DONE

1. **Documented why the TV needs to be on for SSH.** Added to `docs/services/lg-tv.md`: a paragraph in "Apply the files" (standby = no Linux = no `dropbear`; `television-apply` never wakes the set; `no SSH answer from 192.168.1.10`; wake with `nix run .#television-open -- --no-open --timeout 60` or the remote), the standby sentence in "Power", a Traps bullet, and the same note in `pkgs/television/README.md`.
2. **Built btop 1.4.8 for the set.** Added `packages.btop-armv7l-static` (`flake/parts/packages.nix`): root nixpkgs imported with `localSystem = system`, `crossSystem = { isStatic = true; config = "armv7l-unknown-linux-musleabihf"; }`, `btop.overrideAttrs` adding `-DBTOP_GPU=OFF`; `FEATURES.md` package count re-stamped 67→68 (doc-counts green).
3. **Carried btop in the television package.** `pkgs/television.nix` parameter `btopArmv7lStatic ? null`, linked as `share/television/btop`; the build refuses a non-32-bit-ARM ELF (shared `check_arm_elf` helper with hwid); `btop-run` copied and parsed under BusyBox sh; all call sites wired (`flake/parts/packages.nix`, both apps in `flake/parts/apps.nix`, `modules/nixos/services/television-hook.nix`); the package and apps descriptions mention btop.
4. **Added the login profile and hwid PATH link.** New `pkgs/television/profile`; copied into the package and parsed under BusyBox sh; `profile` sets `/home/root/.local/bin` on PATH once. `apply.sh`: facts `btop`, `btop_run`, `profile`, `hwid_path`; writes btop binary `/var/lib/webosbrew/systemnix/btop`, launcher `/home/root/.local/bin/btop`, hwid symlink `/home/root/.local/bin/hwid`, `/home/root/.profile`; runs `btop --version` on armv7l and strips ANSI; leaves files alone when the tree carries none; usage text updated.
5. **Docs updated.** `docs/services/lg-tv.md` ("btop", "The fingerprint of the set", table rows for hwid/btop/profile, hand-install note, interactive-shell PATH paragraph); `pkgs/television/README.md` (table, hwid/btop sections, profile, Undo); `FEATURES.md`; `dprint check` rc 0; `scripts/check-doc-links.sh` OK.
6. **Tests updated and green.** `tests/test-television-hook-vm.nix`: legs 27/28 for btop's binary and launcher (missing/stale, apply, hashes, executable, not run on non-ARM stand-in, none carried leaves files); leg 25/26 assert `ok hwid_path`, the symlink and its target; leg 21 asserts `ok profile` and byte equality; leg 22 includes `.profile` in the untouched list; comments for legs 27/28. `television-hook-vm` rc 0 (456 s), `television-hook` green, `doc-counts` green.
7. **Installed on the live set by hand in the tree's exact bytes** (because the apply stops at the browser install): btop binary sha256 `785f5af2…`, launcher sha256 `56ec85d4…`, `/home/root/.profile` sha256 `743d584e…`, `/home/root/.local/bin/hwid` → `/var/lib/webosbrew/systemnix/hwid`. Verified `hwid` and `btop --version` in a fresh interactive login shell; btop TUI started via the login shell.
8. **Cleanup.** Removed `/tmp/btop-test`, `/tmp/btop-test2` and the 118,280,444-byte `/media/developer/systemnix-chromium.ipk` copy left by the failed apply; the watch may recreate the copy on its next failed run.
9. **Live facts read back.** `nix run .#television -- --check` printed `ok profile`, `ok hwid_path`, `ok btop`, `ok btop_run`, `note hwid … fingerprint: b282420d…`, `note btop … btop version: 1.4.8`.

## b) PARTIALLY DONE

1. **The tree is not deployed.** All changes are committed by the auto-commit daemon, but no `nix run .#deploy` landed; the running generation's `television-hook.service` does not carry btop/profile/hwid-link, and the live set has them only because I put them there by hand. Until a deploy (or the watch does not have the new package), the next apply from the old generation would not put them.
2. **The full apply path never ran end-to-end on the real set.** `nix run .#television` stopped in `install_browser` before the writes; the VM proves the apply with stand-ins, and the live `--check` proves the hashes, but no live apply line `ok profile`/`ok btop`/`ok hwid_path` has been read from the script on the set.
3. **The set still differs from the tree in three pre-existing facts:** hook `71394ccb…` vs `05e90daa…`, hwid binary `2a0cd11a…` vs `8ae28877…`, WebOS Chromium `1.1.38` vs `1.1.39`. The btop/hwid-link/profile facts are equal.
4. **`/home/root/.profile` ownership is unverified over time:** it is a whole tree-owned file; persistence across a reboot and preservation of any owner edit were not tested.
5. **The interactive login PATH is proven by manual `ssh -tt` only**, not by a check or VM leg.
6. **THE todo/report harvest:** §f is deliberately not harvested into `TODO_LIST.md`/`docs/todo/*` because the owner asked for the report and to wait for instructions (noted in §f).

## c) NOT STARTED

1. **Fix WebOS Chromium 1.1.39 installation** and its interaction with `television-apply` ordering; inspect `/usr/bin/luna-send` reply handling (`subscribe:true`, status 30) and remove the `ipk` copy on failure.
2. **Add a login-shell resolution fact** to `apply.sh`'s `read_state` (`sh -l -c 'command -v hwid; command -v btop'` or similar), with a VM leg.
3. **Deploy the tree to evo-x2** and verify the hook watch's generation carries the new files; then run a real `television-apply` after the browser fix and read the `ok` lines.
4. **Resolve the foreign evo-x2 eval failure** (`platforms/nixos/system/btrfs-health.nix:66 config.nix.storeDir missing`, committed 15:57 by another session); not touched, reported here.
5. **Update `docs/DOMAIN_LANGUAGE.md`** for btop/profile/login PATH terms (not done; runbook and README only).
6. **Ship btop themes/config or decide not to** (the package has 41 theme files in `/nix/store`, none copied to the set; built-in Default and TTY work).
7. **Test `.profile` after a real reboot/standby** and decide ownership/merge strategy.
8. **Push** the tree changes (auto-commit daemon committed them locally; origin state not checked; no push made).
9. **Run a full `nix flake check --no-build`** (not run; only targeted checks and formatter were run).

## d) TOTALLY FUCKED UP!

1. **I declared btop/hwid installed while the owner's interactive shell could not find either.** `ssh -tt` login shells reset PATH via `/etc/profile`; my non-interactive `ssh` probe misled me and I wrote "that directory is in the PATH of the set" into `docs/services/lg-tv.md`. Owner hit `hwid: not found`, `btop: not found`, then the direct binary's locale error. Real fix: `/home/root/.profile` and the `hwid` symlink, landed at 18:10–18:17 after the complaint.
2. **Ran a live full apply where the known Chromium failure made it abort before any write** — wasted 90 s and copied 118 MB to the set's small partition (removed afterwards). The runbook already documented the failing watch step; I read it too late.
3. **`nix fmt` reformatted unrelated shared hunks** in `flake/parts/apps.nix` (check-on-broadwell) and `tests/test-television-hook-vm.nix` (standinHostKey, hostKeys list, hookModule import) — pure formatting noise carried into auto-commit.
4. **First evo-x2 eval error was truncated by my own `tail -5`**, hiding the `storeDir` cause until a second run wrote the log to `~/.cache/tv-btop/evox2-eval.log`.
5. **The `.profile` I wrote is a whole-file overwrite** with no preservation of owner edits; currently it replaced an absent file, but the risk is real and was not designed away.
6. **I did not read the tree's own warning about the watch failure before running `nix run .#television`**; the same mistake is listed under forgotten items because it cost both time and a full-size copy.

## e) WHAT WE SHOULD IMPROVE!

1. **Always prove a command from the user's actual shell** (`ssh -tt` login, `sh -l`, the prompt) after putting a file on PATH; non-interactive SSH is a different environment.
2. **Put the environment contract in the check**: `--check` should ask a login shell what `command -v hwid` and `command -v btop` return, not infer from file existence and a PATH line.
3. **Make `television-apply` continue past an optional browser failure or do the writes first**, and delete its 118 MB copy on every failed install; a failing optional component must not hold the hook/hwid/btop/profile host at an older state.
4. **Never apply to the live set before reading its last watch journal and known failure notes**; use `--check` and the runbook's current state, not only the desired tree.
5. **Own `/home/root/.profile` carefully**: a marked block or a separate sourced file so owner edits survive.
6. **Read full eval errors from a file**, never a tail; keep logs under `~/.cache/tv-btop/`.
7. **For shared files, consider whether formatter churn is yours**; if not, report or avoid unrelated hunks instead of letting them land silently.
8. **Bring the remaining DIFFs to zero** (hook, hwid binary, browser version) after fixing the blocker, so `--check` exits 0 and the watch stops failing every 10 minutes.

## f) Up to 50 things we should get done next

_Deliberately not harvested into `TODO_LIST.md`/`docs/todo/*`: the owner asked for the report and to wait for instructions; if this set is kept, the rows go to `docs/todo/desktop.md` (television) and `docs/todo/pipeline.md` (apply ordering) with this report as source._

1. Fix WebOS Chromium 1.1.39 install in `pkgs/television/install-browser.sh`: use `subscribe:true`, read the install service reply/status, handle the empty `luna-send` answer, and verify version 1.1.39.
2. Remove `/media/developer/systemnix-chromium.ipk` on every failed install (the open todo row in `docs/todo/desktop.md` line 251 already asks this).
3. Reorder `pkgs/television/apply.sh` so hook/certificate/key/hwid/btop/profile are written and read before the optional browser install, or continue and report the browser DIFF after applying the rest.
4. Add a VM leg for a failed browser install: the rest of the files still land, the copy is removed, and the unit reports the browser step.
5. Deploy the tree (`nix run .#deploy`) once the tree is clean; verify the generation carries `btop-armv7l-static` and the deployed `television-hook.service` package includes btop/profile/btop-run.
6. Run a real `nix run .#television` on the awake set and read `ok btop`, `ok btop_run`, `ok hwid_path`, `ok profile`, `note btop … 1.4.8`, with no `DIFF` for those facts.
7. Read `nix run .#television -- --check` to zero DIFF (hook `05e90daa…` vs `71394ccb…`, hwid `8ae28877…` vs `2a0cd11a…`, browser 1.1.39) after the fix.
8. Add a `login_path` fact to `read_state` (`sh -l -c 'command -v hwid; command -v btop'`), and a check line asserting both resolve to `/home/root/.local/bin/{hwid,btop}`.
9. Add a VM leg for the login profile: after apply, run a login shell and read `command -v hwid` and `command -v btop`.
10. Decide `.profile` strategy: preserve owner content (managed block/sourced file) or keep whole-file ownership; update `profile`, `apply.sh`, docs and tests together.
11. Test `/home/root/.profile` after a real reboot/standby of the set and a fresh interactive login.
12. Decide whether to ship `share/btop/themes` (41 files) and/or a fixed `btop.conf`; if yes, add facts and VM legs for them.
13. Update `docs/DOMAIN_LANGUAGE.md` with `btop`, `profile`, `hwid_path` or the login-PATH term.
14. Add a check or unit test in `tests/test-television-hook.nix` that the television package carries `share/television/btop-run`, `profile`, and (with a fixture) `btop` after the ARM ELF check.
15. Add a flake check for `tv` package contents comparable to `tests/test-hardware-identity-config.nix` for hwid.
16. Handle the foreign evo-x2 eval failure (`platforms/nixos/system/btrfs-health.nix` `config.nix.storeDir` missing) with its owning session; do not mix it into this change.
17. Re-run `nix eval .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` once the foreign file is fixed and record the result.
18. Run the full `nix flake check --no-build` on the final tree.
19. Push the auto-commit commits when the owner asks; verify origin state first.
20. Harvest items 1–14 into `docs/todo/desktop.md` and `TODO_LIST.md` when instructed, with this report as Source.
21. Check whether `/home/root/.profile` survives a Homebrew Channel update or LG firmware update; include it in the boot check.
22. Add a `television-apply` preflight that warns when the browser version differs from the pin, so an owner knows the apply will stop there.
23. Measure btop's memory/CPU on the set (1.3 GB RAM TV) and confirm it leaves enough headroom; document the reading.
24. Confirm `btop` TUI works with the set's default terminal types (the set has `/etc/terminfo/x/xterm`, `xterm-256color`, `screen-256color`, `linux`); add a note to the runbook.
25. Check whether `hwid` on the set should also be updated to the tree's newer hash (`8ae28877…`) after the apply works; then re-read the fingerprint (`b282420d…`).
26. Keep `--check` output free of the ANSI escapes from btop's `--version`; already stripped by `sed`, add a test/Golden if desired.
27. Consider avoiding `nix fmt` churn on unrelated shared files in future sessions; if it happens, split or report it.
28. Add a log-capture convention note (`~/.cache/tv-btop/evox2-eval.log`) for the next television session.
29. Validate `profile`'s case-guard idempotence through `/etc/profile` in the VM (`PATH` not duplicated across repeated login shells).
30. Re-check `docs/services/lg-tv.md` after the browser fix: replace the hand-install paragraph with the real apply result.
31. Re-check `pkgs/television/README.md` Undo lines after profile/hwid link changes (`rm` of `.profile`, both `.local/bin` files).
32. Confirm the `btop` launcher's `export LANG=C.UTF-8` is sufficient for all terminal locales / no `--force-utf` needed; already probed with `LANG=C.UTF-8` and `TERM=xterm-256color`.
33. Add `btop`'s version to the runbook's read commands after the next apply; currently `ssh root@… btop --version` works through PATH.
34. Check that `/home/root/.local/bin` is created by apply before the hwid symlink and btop launcher in every path (VM legs cover).
35. Confirm no `/home/root/.profile` existed before this change (was absent on 2026-12-31) and record the baseline.
36. Review whether `hwid_path` should compare `readlink -f` or exact target; currently exact `/var/lib/webosbrew/systemnix/hwid`.
37. Add `btop`/`profile` to the `meta.longDescription` of `pkgs/television.nix` if not already complete (currently mentions hwid and btop only).
38. Check whether `btop` should be executable for non-root users; currently mode 755 root-owned and the set's shell is root; if the set ever gets a user, revisit.
39. Ensure cleanliness of the live set after future watch failures (the watch will re-copy the 118 MB ipk).
40. Confirm `television-open` wake + btop/SSH path works in the same session after the set goes to standby again (wake test by owner or agent when off).
41. Check whether `profile` should also export `LANG=C.UTF-8` for interactive shells? (btop wrapper sets it; other tools may benefit; owner decision).
42. Document the `/etc/profile` PATH reset in `docs/agents`? Runbook already owns the set; optional.
43. Verify that the next `nix run .#television` after a fix does not overwrite the owner's btop config unexpectedly (apply only writes binary/launcher/profile).
44. Record the exact live check output in a follow-up report after the deploy.

## g) Questions for the owner (up to 3)

1. **Chromium 1.1.39 blocker:** should I fix the WebOS Chromium install and the `television-apply` ordering now (so the full apply/watch works and the remaining hook/hwid/browser DIFFs clear), or leave that known failure for another session?
2. **`/home/root/.profile` ownership:** may the tree keep replacing the whole file on every apply, or should it own only a managed PATH block / sourced file so your own profile lines survive?
3. **btop configuration:** should the tree also carry btop's themes/config (`share/btop/themes`, a fixed `btop.conf`), or is the built-in Default/TTY theme and the set's auto-created config enough?
