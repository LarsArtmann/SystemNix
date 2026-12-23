# Television, final state of the session of 2026-12-21 to 12-23: the watch live and green, the boot proven by a real boot, port 23 closed to the LAN; a wrong count of mine corrected; the dashboard fails at its stop

**Scope.** This report covers one session's work: the television (`docs/services/lg-tv.md`), its boot hook, its hook watch (`television-hook.service`), its dashboard page, and what that session met on the way. It describes `1b8c905db` (`git rev-parse --short HEAD` at 03:41 on 2026-12-23); this report, three new queue rows and one corrected sentence in `AGENTS.md` are uncommitted at that pin.

**Verified here** (each a command run in this session, most between 22:15 on 2026-12-22 and 03:41 on 2026-12-23):

- `journalctl -u television-hook.service --since "2026-12-22 22:17"`: 33 runs finished, 0 failed, 0 `cannot read the key`; 32 end in `the television carries what this generation carries`, one in `the television differs from this generation, applying it:` (01:58:03 to 01:58:18).
- `journalctl -u television-hook.service --since "2026-12-20"`: 127 `Failed with result` lines, 80 on 2026-12-21 and 47 on 2026-12-22, the first at 10:49:32 on 2026-12-21.
- `journalctl -g television-hook` over the failing period: 127 `Triggering OnFailure` lines, 105 lines `desktop notification suppressed (rate limit 1/h)`, 55 `FAILED:` lines of `service-health-check`, 26 of its first-failure lines.
- `readlink /nix/var/nix/profiles/system` and `/run/current-system`: generation 1082 since the deploy of 01:03:49 (exit 0 at 01:38:49; profile anchor repaired, boot entry anchored).
- From the frozen worktree at `256c745b3`: `checks.x86_64-linux.television-hook` rc 0, `checks.x86_64-linux.television-hook-vm` rc 0, the evo-x2 toplevel evaluates (rc 0, `nzwamjhy218pj1hx67di1inypc8pi276`) and builds (rc 0, `4p98xdfm2k16hxldb07gmqf2i888xr3m`); the unit text of that system read back (`DynamicUser=true`, two `LoadCredential` lines, `ProtectHome=true`, no `User=`).
- On the set over SSH at 22:23: uptime 5514 s, so its kernel started at 20:51:01 on 2026-12-22; `/tmp` is tmpfs and holds forty entries at `2021-01-01 01:00`, forty-five at `2026-12-21 18:20` and twenty-two at `2026-12-22 20:51` and later; `/tmp/systemnix-hook-ran` holds `37`; the first run of the watch printed `ok ran this boot at boot, 37 s after the kernel started`.
- TCP connects at about 01:12: from `rpi3-dns` to the set, port 23 no answer (rc 124 after 5 s), port 22 connected (rc 0), port 8080 refused (rc 1); from evo-x2, port 23 connected (rc 0).
- `ss -tnH state established` at 03:35: two connections from evo-x2 to the set's port 3001 and one from the set to evo-x2 port 443.
- `journalctl -u television-dashboard.service`: its stop of 22:16:08 on 2026-12-22 ended at 22:16:13 with `shutting down: context deadline exceeded`, exit 1 and `Triggering OnFailure= dependencies`; once in its journal; `TimeoutStopUSec=1min 30s`; `pkgs/television-dashboard/cmd/television-dashboard/main.go` lines 164 and 194 to 196 (grep, not a full read).
- `pkgs/television` built rc 0 from the frozen worktree with the one diff of `apply.sh`; `nix run .#television -- --check` printed the new `last run` note against the real set (14 lines `ok`); the note is live (9 lines in the journal of the watch).
- `bash scripts/check-todo-system.sh`: rc 0, `OK: TODO queue/library structure clean`, before the three rows of section f) were added; run again after them (see the end of this report).

**NOT verified here:**

- The dashboard page on the screen of the set. I saw it headless on 2026-12-21; tonight I read one open connection from the set to port 443 of evo-x2 and nothing else. A person has not looked.
- Why the set booted at 20:51:01 on 2026-12-22. I did not read the set's own boot reason.
- The path of the watch for a set that does not answer. No live run has hit it yet (32 carries, one apply).
- The dashboard's failed stop was read from the journal and from six lines of its code; it was not reproduced in isolation.
- The change another session is making to this area right now (commits `bf8e205b7` at 02:40:48 and five more until 03:19 on the module and under `pkgs/television`): not read, not touched.
- The five smoke failures of the 01:03 deploy, the failing Hydra jobset and the Crush wire capture: named from the deploy log, not investigated.
- CI workflows, the other hosts, everything outside the television.

## The three questions first

**What did I forget?** Four things. (1) I shipped a timer unit on 2026-12-21 without ever starting it in its real shape; it failed 127 runs over twenty hours. (2) I stopped the broken unit by hand twice and wrote an estimated time (07:15) where the fact was 07:21:41. (3) I did not read the watch's first run after a switch on 2026-12-21, which my own rule of today says to do. (4) I did not look at how the dashboard service stops; it has failed its only stop since it went live.

**What could I have done better?** The counting. I read the number of failed runs once, from a capture of the whole journal, wrote 129 into ten documents, and "corrected" a right figure (three runs under generation 1080) into a wrong one (four). Two switch transactions had quoted the unit's status, and my match counted the quoted lines. The unit's own journal says 127. I also printed a whole-journal capture to my own context once (more than three thousand lines).

**What can I still improve?** The three rows this report adds: the dashboard's clean stop, a test of the apply path against a fake set, and a stamp metric with an alert for the watch (it was found by accident). Beyond them the toast text (the cause was in the unit's journal on every run and the toast did not carry it) and the intake of other sessions' work in the same files.

## a) FULLY DONE

| What | Evidence | Files |
| --- | --- | --- |
| The boot hook runs at a real boot of the set. The build no longer rewrites its first line into a store path; the hook writes the age of the kernel into the set's `/tmp` as the proof. | The set started at 20:51:01 on 2026-12-22; the hook ran 36 s after the kernel started (`ok hook 26d753db…`, `ok shebang #!/bin/sh`, `ok ran this boot at boot, 37 s after the kernel started`, read by the watch at 22:18:00). Live since generation 1079 (2026-12-21 10:49); applied by hand on 2026-12-21 at 09:20. | `pkgs/television/50-systemnix`, `pkgs/television.nix` |
| The root shell on port 23 of the set answers evo-x2 alone. | Closed by hand on 2026-12-21 (04:33 and 09:20); after the real boot of 2026-12-22 the rule is back (`ok rules 6`, `ok telnet_rule 1`), and from `rpi3-dns` port 23 is dropped while port 22 connects (01:12). | `pkgs/television/50-systemnix` |
| The hook watch runs under a user of its own with the key as a credential. | `DynamicUser=true`, `LoadCredential`, `ProtectHome=true` in the built system; live since generation 1081 (22:18 on 2026-12-22, another session's deploy of `256c745b3`); 33 runs, 0 failures since. | `modules/nixos/services/television-hook.nix` |
| A VM test starts the real unit with a key of another user. | `checks.x86_64-linux.television-hook-vm` rc 0 on the new shape and rc 1 on the first shape with its control leg (runs of 14:20 on 2026-12-22, and rc 0 at `50140facb` and `256c745b3`). | `tests/test-television-hook-vm.nix`, `tests/default.nix` |
| The pure check of the unit's shape. | `checks.x86_64-linux.television-hook` rc 0 (11 cases, 5 legs). | `tests/test-television-hook.nix` |
| The watch applied the generation's files to the set by itself for the first time. | 01:58:03 to 01:58:18 on 2026-12-23: a hook of another version (`c5f779f5…`, applied by hand at 01:56:25) and an unmounted store were replaced by the generation's (`26d753db…`, store mounted), the hook started there, and the second comparison read `carries what the tree carries (apply)`. | the same unit |
| `television-apply --check` says that the date of its `last run` note is the reading of the set's clock. | Built rc 0 with that diff; the check printed the line against the set; live since generation 1082 (9 lines in the journal of the watch). | `pkgs/television/apply.sh` |
| The dashboard page carries a guard for the engine of the set (Chrome 87). | `TestThePageNeedsNothingNewerThanTheSet` green, and red on a mutant with `structuredClone` and `color-mix()`; `go test ./...` of the package ok. | `pkgs/television-dashboard/internal/page/page_test.go` |
| The runbook, the queue and the record. | `docs/services/lg-tv.md` (the watch, the stale clock, the by-hand trap), `AGENTS.md` (one bullet, five rules), `CHANGELOG.md`, `FEATURES.md`, the index of `docs/status/README.md`, the row of the queue ticked on both surfaces, the earlier report annotated (section i). | those files |

## b) PARTIALLY DONE

1. **The dashboard page on the set.** It is served (port 80 of `tv.home.lan` answers 301 to HTTPS) and the set holds one connection to port 443 of evo-x2 (03:35). Nobody has looked at the screen since the set booted. Blocker: a person in front of the set. Effort: S (the owner's look).
2. **The watch when the set is off.** The path exists (`the television does not answer … nothing to compare`, exit 0) and is covered in the VM test; no live run has taken it. Nothing is missing in code; the proof is. Effort: S (read the journal after the set was off).
3. **This area is being changed by another session right now.** Between 02:40:48 and 03:19:02 six commits changed the module, the package and the tests of the television (the certificate of dnsblockd as an entry in the database of the set's browser, by the new wording of the module); a hook of another version was applied by hand at 01:56:25 and replaced by the watch two minutes later. Not mine, not read. Effort: S (that session reads the trap in the runbook).
4. **The record of the hook on the set.** The age of the kernel is right in it; the date is the set's clock, which starts hours behind. The check says so now; the hook itself could write the real time once the clock stands. Effort: S.

## c) NOT STARTED

1. The fate of the root shell on port 23: keep it for evo-x2, or remove it for good. The owner's decision (row 227 of `docs/todo/desktop.md`). Priority: the owner's.
2. A test of the apply path of `television-apply` against a fake set in a VM (row added). Why not: found while writing this report. Priority: high.
3. A stamp metric and an alert for the watch (row added). Why not: the same. Priority: high.
4. The clean stop of the dashboard (row added). Priority: high.
5. A toast that carries the last line of the unit's own journal. Why not: the limit of three new rows per session is reached. Priority: medium.
6. `deploy.sh`: say at step 1c how far a frozen tree is behind master (row of 2026-12-22 in `docs/todo/pipeline.md`). Not started. Priority: medium.
7. The Hydra jobset `flakes:systemnix-evaluates` fails for `evo-x2-evaluates` (a smoke line of the 01:03 deploy). Not investigated. Priority: high, not this area.
8. The Crush wire capture smoke fails its expectation (`thinking: expected enabled, wire carried absent,enabled`) on two deploys. Not investigated. Priority: medium, not this area.

## d) TOTALLY FUCKED UP

1. **I shipped a timer unit that could never work.** `television-hook.service` went live with generation 1079 on 2026-12-21 10:49 as root without capabilities, reading the owner's key under `/home` itself, which such a root cannot open. It failed on each of its 127 runs (123 under generation 1079 to 07:19:47 on 2026-12-22, three under 1080 at 17:38:06, 17:48:06 and 17:58:06): 22 toasts on the owner's desktop, 105 notifications suppressed, 55 `FAILED:` lines of the health checker, and the cause on every line of its journal. Severity: no harm beyond noise and twenty hours without the watch. Root cause: the pure test read the unit's attributes and ran its script by hand. Mitigation and fix: the timer stopped by hand (07:21:41 and 18:04:12), the unit reshaped, a VM test that starts it. Fixed and live.
2. **I wrote a wrong count into ten documents.** 129 and 125 for 127 and 123, four runs under generation 1080 for three, 24 toasts shown for 22. Severity: the record lied for over six hours. Root cause: one read, from a whole-journal capture that held the unit's lines again inside the two switch transactions' reports; and a "correction" that turned a right three into a wrong four. Fixed at 03:05 on 2026-12-23 in every living document; the earlier report carries an annotation (section i) and keeps its wrong text.
3. **The dashboard service fails a clean stop.** At 22:16:08 on 2026-12-22 the switch to generation 1081 stopped it; five seconds later it printed `shutting down: context deadline exceeded` and exited 1, and the failure route fired. Severity: a false failure alert at every deploy that restarts it; the set's page is interrupted for about two minutes at a switch either way. Root cause: `httpServer.Shutdown` waits five seconds for open connections (the browser of the set holds one) and main treats the deadline as an error. Not fixed (row added).
4. **Not mine, and met on the way:**
   - From 08:21 (`e09ea0012`) to 21:16 on 2026-12-22 no tree could build the evo-x2 system: the lock wave moved the `media-atlas` input to `ea527af`, whose own test fails (`docs/catalog/domain.d2 is stale`). Another session fixed and pushed the repository (`c9aa8a0`) and re-floated the lock.
   - A `nix flake check --no-build` of another session in the shared tree (21:37:52, 1.29 GB in five seconds) pushed I/O pressure to 27 to 31 %; the entry gate refused my deploy at 21:42:56 and three attempts of other sessions between 20:18 and 20:53.
   - The post-switch smoke of the 22:18 deploy ended with exit 3 on four checks (Crush wire capture, Monitor365 API and page, llama-chat router); that of the 01:38 deploy with five (llama.cpp Embeddings 503, its endpoint, Crush wire capture, CPU of llama-chat and llama-embeddings, the Hydra jobset).
   - The Prevention Layers table of `AGENTS.md` is unformatted by another session's edit (the formatter wants a realignment; a copy proved that only whitespace changes).

## e) WHAT WE SHOULD IMPROVE

1. **The first start of a new unit belongs in a VM test before a timer finds it on the host.** Written as rule (2) of the bullet in `AGENTS.md`. Next: make it a gate (a lint that refuses a new timer unit without a VM test that starts it).
2. **A count is read through the unit's own journal and written down when a second read agrees.** Rule (5) of the same bullet. Next: the toast and the health checker could print the count themselves.
3. **A toast should carry the cause.** The unit printed `cannot read the key …` on every run; the toast said "Scheduled task failed". Fix: the failure route appends the last line of the unit's journal.
4. **A unit that fails from its first run should page.** Three failed runs in a row, or a failure within ten minutes of a unit's first start, should be a page and not a toast. Fix: a rule on the stamp metric (the row added).
5. **A lock wave should build what it moves.** A wave that moves an owner input to a tip whose package cannot build blocked every deploy for thirteen hours. Fix: after a wave, a Hydra job that builds the evo-x2 toplevel, or the wave itself runs `nix build … --dry-run` and keeps the old lock on a failure.
6. **A deploy from a tree frozen hours earlier should say so.** Step 1c prints the rev; it should print the distance from master and warn past a day (the row in `docs/todo/pipeline.md`).
7. **The whole-flake walk of a session should not starve deploys.** A `nix flake check --no-build` in the shared tree produced more I/O than the gate tolerates. Fix: the pre-commit hook's walk and any manual walk under `IOWeight` and an idle I/O class (`systemd-run --scope -p IOWeight=10`).
8. **Two sessions on one module.** A by-hand application of an undeployed version was replaced by the watch within two minutes; the runbook says now how to try one. Next: who works on a module should be visible (a line in the runbook's header, or the queue's NOW block).
9. **A stop is not a failure.** A service asked by systemd to stop must exit 0, whatever its connections do. Fix: the row added for the dashboard; a lint or a pattern for the other Go services of the tree.
10. **Read a unit's first run after a switch that created it.** Rule (3) of the bullet. Next: `deploy.sh` could print, after the switch, the units it created and whether their first run ended well.

## f) Things to get done next

Nineteen real items, ranked; not padded to fifty. "Row" means the item is in `TODO_LIST.md` and its library with the same title.

| # | Task | Impact | Effort | Category | State |
| --- | --- | --- | --- | --- | --- |
| 1 | Dashboard: end a clean stop with exit 0 (streams end on shutdown, a deadline closes the listener and is not an error, a test with one open stream). | High | S | Bug | Row (new) |
| 2 | Watch: a stamp metric (`television_hook_*`), a rule after three failed runs and one for a day of silence, a Gatus check. | High | M | Observability | Row (new) |
| 3 | `television-apply`: a VM test with a fake set that reads compare, apply and the second compare; legs for a set that is off and an apply that fails halfway. | High | M | Quality | Row (new) |
| 4 | Owner: look at the dashboard page on the screen of the set and say what it shows. | High | S | Verification | The owner's |
| 5 | Owner: decide the fate of the root shell on port 23. | High | S | Decision | Row 227 |
| 6 | Toasts carry the last line of the unit's journal. | Medium | S | Feature | Not harvested: the limit of three new rows |
| 7 | `deploy.sh`: distance of a frozen tree from master at step 1c, warn past a day. | Medium | S | Feature | Row (`docs/todo/pipeline.md`) |
| 8 | After a lock wave, build the evo-x2 toplevel before the wave stands. | High | M | Pipeline | Not harvested: belongs with the wave's owner |
| 9 | Find why `flakes:systemnix-evaluates` fails for `evo-x2-evaluates` in Hydra. | High | M | Bug | Not harvested: Hydra's area |
| 10 | Crush wire capture smoke: fix the stale expectation (`thinking`, `reasoning_effort`). | Medium | S | Bug | Not harvested: crush's area |
| 11 | Read the watch's first run after the deploy that carries the other session's certificate change (a real apply with a changed store design). | Medium | S | Verification | For that session |
| 12 | Run the whole-flake walk under an I/O weight and an idle class. | Medium | S | Pipeline | Not harvested |
| 13 | `AGENTS.md`: realign the Prevention Layers table (whitespace only, proven on a copy). | Low | S | Cleanup | For whoever commits that file next |
| 14 | The hook writes the real time once the clock of the set stands. | Low | S | Feature | Not harvested |
| 15 | `docs/services/rpi3-dns.md`: the `nc` of BusyBox waits after a connect, so a probe goes through bash's `/dev/tcp`. | Low | S | Documentation | Not harvested |
| 16 | `docs/status/`: more than fifteen live reports again; archive the oldest to the manifest. | Low | S | Cleanup | docs-health |
| 17 | Two websocket clients hold port 3001 of the set: name them (Home Assistant's integration and one more) and read whether they disturb each other. | Low | S | Investigation | Not harvested |
| 18 | Read the journal of the watch once after the set was switched off for a night (the path that no live run has taken). | Medium | S | Verification | For the next session |
| 19 | A gate that refuses a new timer unit without a VM test that starts it. | Medium | M | Quality | Roadmap |

## g) Questions I cannot answer myself

1. **The set started at 20:51:01 on 2026-12-22. Did you switch it off from the mains, or did it start on its own?** I looked from evo-x2 only: its uptime, its `/tmp`, its stamp. A rooted set that reboots unasked is worth knowing; I did not read its boot reason, to keep this report to what I did.
2. **Port 23 of the set: keep the shell for evo-x2 alone, or remove it for good?** The rule holds after a real boot (from the Pi it is dropped, from evo-x2 it connects). Removing it for good means replacing the daemon of the Homebrew Channel at every boot. Row 227 waits for this.
3. **Is the change to the certificate of the television yours?** Between 02:40 and 03:19 on 2026-12-23 six commits changed the module, the package and the tests (the certificate as an entry in the database of the set's browser), and a hook of another version was put on the set by hand at 01:56:25. If that is your other session, I leave the area to it; if it is not, something writes there unasked.
