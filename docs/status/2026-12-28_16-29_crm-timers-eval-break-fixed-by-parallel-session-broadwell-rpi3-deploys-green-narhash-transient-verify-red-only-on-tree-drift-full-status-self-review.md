# Broadwell and rpi3-dns deploy green after the crm timers eval break; the break was fixed by a parallel session under mine, the narHash mismatch was transient, and verify is red only on tree drift; full status with self-review

Written at 16:29 on `b0037a2bd` on the owner's prompt (a full status with sections a to g, up to fifty next items, up to three questions, then wait), by the interactive session that triaged the pasted eval failure of `nix run .#deploy-broadwell` and the narHash failure that followed it. The owner's deploys ran in parallel from an ssh session on evo-x2 (`192.168.1.150`) against the same checkout this session edits; another session was fixing the same file at the same time.

## Scope: what this report verified, and what it did not

**Verified with commands/artifacts:** the eval of `systemd.timers` on broadwell and on evo-x2 (`nix eval … --apply 'x: builtins.attrNames x'`, both green); the six `crm-*` timers render on evo-x2 and `services.crm-server.carddavProjection.enable` reads `false` there with accounts `["default","work"]`; the parse of `modules/nixos/services/crm.nix` (`nix-instantiate --parse`); both deploys by their own logs (`~/.cache/broadwell/deploy-20261228-141643.log` exit 0, `~/.cache/rpi3/deploy-20261228-141422.log` exit 0) including the post-switch probes they print; the full `nix run .#deploy-broadwell -- verify` at 14:59:40 (`~/.cache/broadwell/deploy-20261228-145940.log`, exit 1) with its one FAIL leg read from the log at line 22; the git state (HEAD, per-commit timestamps, `flake.lock` untouched since `23b4836de` 12:05:15).

**Not verified, and why:** the mechanism of the narHash mismatch is INFERENCE, never proven (no fetch logging, and the retry succeeded against the same unchanged lock, so there is nothing left to inspect); the parallel session's intent behind the crm carddav restructure (a committed semantic change by another session, accepted as-is per the never-revert rule); the four `file:///home/lars` occurrences in `flake.lock` (counted with grep only — the node names, revs and purposes were never enumerated; the first jq query was shape-wrong and matched only `locked.url`, while git inputs keep the URL in `original.url`); the seven daemon commits of 14:40–15:03 were dated but their contents were not reviewed (not needed for any verdict of this session).

Pinned: report time 2026-12-28 16:29 CET, HEAD `b0037a2bd`.

## Timeline of the session (facts only)

- ~14:05 — owner pastes the eval error: `attribute 'systemd.timers' already defined at crm.nix:822:9` … `at crm.nix:1000:9` (`systemd.timers = lib.mkIf cfg.carddavProjection.enable (builtins.listToAttrs …)`), thrown while evaluating the flake root. Every host eval was dead, deploys included.
- Session read both regions: six per-name timers (`crm-backup`, `crm-alarm-byphone`, `crm-alarm-journal-growth`, `crm-alarm-projection-lag`, `crm-alarm-memory-budget`, `crm-liveness`) plus a whole-`systemd.timers` assignment at line 1000 in one set literal. Grepped for other duplicate paths: none (`systemd.services` once at :493, `assertions` once at :1017). File clean, daemon-owned history.
- Session applied a two-edit fix: merged all six timers plus the carddav `listToAttrs` into one `lib.mkMerge` block; deleted the line-1000 assignment. `nix-instantiate --parse` green.
- Within about a minute the verification grep found DIFFERENT content at different line numbers: a parallel session had rewritten the file (per-name timer paths at :750–810 plus one per-name `systemd.timers."crm-carddav-projection"` at :983) and the daemon had committed it as `28c577679`. The session's fix was superseded uncommitted; the session stood down and flagged the race and the semantic change to the owner (per-account projection units → one unit).
- Session verified the landed fix: broadwell `systemd.timers` evals green; evo-x2 evals green with all six `crm-*` timers; the carddav timer correctly absent (feature off there).
- 14:11:44 — owner's next deploy attempt failed in the archive step: `mismatch in field 'narHash' of input '{"__final":true,…,"narHash":"sha256-5X+vxeMEGjtzcfg+DHw85XBkfgJjBFDl4V/sRq+UDJU=",…,"rev":"28c577679…"}', got '{"__final":true,…,"narHash":"sha256-RhbM1unULxxgARuyEP1QcRhDqBECB8FODmE0W50zQa0=",…}'` — `the flake and its inputs could not be copied to root@192.168.1.47; nothing was deployed`.
- Session's read: HEAD was `28c577679`, tree clean, `flake.lock` last committed at 12:05, and no lock node matched the failing URL under `locked.url`. No repair was made — correctly, see below.
- 14:14:22 — rpi3-dns deploy (25m07s, exit 0): 26 derivations built, switched to `8kxqgjw1s0s6aswj3rzksxa274li13qg-nixos-system-rpi3-dns-sd-card-27.05.20261216.23bf328`; dnsblockd restarted and active (444.6 MB), keepalived active, resolver ready (home.lan answered 192.168.1.150 after 25 s), forward answer fine, block ports 2 of 2, block page `HTTP/1.0 200 OK`, NTP synced.
- 14:16:43 — broadwell deploy (6m40s, exit 0): 340 store paths copied, 111 derivations built on the laptop, switched to `3c0gmzbs5y694dpw9yv3723baqhqca6f-nixos-system-broadwell-27.05.20261216.23bf328`; post-switch probe all green (sshd, NetworkManager, greetd, home-manager-lars, runner, btop window, netbird, client key rendered, ai-meter door `{"status":"ok"}`, LAN profile 192.168.1.47/24, resolvers .53/.151, NTP synced, no failed units).
- Session's state read (~14:35): HEAD six daemon commits past `28c577679`; `flake.lock` still untouched since 12:05; tree clean. Conclusion: the 14:16 success used the SAME lock as the 14:11 failure, so no lock repair was ever needed. Working hypothesis (inference, labeled as such): the 14:11 fetch raced the daemon's commit wave mid-write and computed a tree hash of an unsettled git state; the retry hit the settled tree.
- 14:59:40 — session ran the deploy-invited full verify (`nix run .#deploy-broadwell -- verify`, exit 1): every leg green except ONE FAIL at log line 22 — `the running system is the configuration's toplevel: got '3c0gmzbs…', want '5sa15n57nl6y0qa33q1wj9kb7n42ib21…'`. The machine runs exactly what the 14:16 deploy switched to; verify compares against HEAD now, and seven daemon commits (14:40:46, 14:43:21 ×2, 14:48:32, 14:51:02 ×2, 14:56:43, 15:03:46) landed after the switch — one of them AFTER the verify had evaluated (so even the "want" hash was stale when printed). Tree drift, not a machine fault; re-deploying would only have chased other sessions' commits.
- Verify's informational lines, judged stale by age (the 2026-12-19 rule): the runner logged 107 error lines since its last declaration, last at 2026-12-27 00:29:28, none in the last five minutes; the NetBird watchdog printed 5 alerts this boot (3 identical lines shown), and its last run read the daemon connected (108 s before), mesh ping to evo-x2 3 of 3 at 1.509 ms; disk 11G used, 452G free of 465G (3%).

## Self-review: what I forgot, what could have been better, what can still improve

**What did I forget?** The parallel-session pre-read that `AGENTS.md` mandates before ANY ad-hoc fix work: `rg -il <error-signature> docs/status/ docs/todo/` + `ls -t docs/status/ | head` + a live-deploy/holder check before the first edit. Another session was mid-fix on the exact file. I checked for duplicate attr paths and file ownership, but not for other sessions. Cost: my 110-line `mkMerge` rewrite lived about a minute before their rewrite superseded it — wasted work, and a third competing version of the file nearly happened. Nothing was damaged (mine never committed; I did not revert theirs), but the mistake was real and repeatable.

**What could I have done better?** Three things. (1) Run the pre-read first — it is ten seconds and it was written down as a rule for exactly this situation. (2) Under race pressure, prefer the minimal fix: the other session's per-name paths were a smaller diff than my `mkMerge` restructure; the maximal-diff option was the wrong default while a parallel fixer was live. (3) My first lock query was shape-wrong (`locked.url` instead of also `original.url`) and produced a false "no such node" that could have sent the diagnosis down a wrong path had the failure not self-resolved; enumerate both fields before concluding absence.

**Did I lie to you?** No. The one soft spot is the narHash "raced the commit wave" wording: it is a consistent hypothesis, not a proven mechanism, and it is labeled inference every time it appears — including here.

**What can still improve (mechanics, not intentions)?** See section e: the pre-read should be a script, verify's drift leg should stop reading as a machine failure, and the archive step could defend itself against the transient mismatch class. Honest process-discipline claims are exactly the class that fails re-verification later — the fixes belong in tools, not in memory.

## a) FULLY DONE

1. **crm.nix eval break — closed.** The duplicate `systemd.timers` attr path is gone from the tree (`28c577679`, parallel session, daemon-carried); the module parses; broadwell's and evo-x2's `systemd.timers` evaluate; all six `crm-*` timers render on evo-x2; the carddav timer is correctly gated (feature off there, accounts `["default","work"]` declared).
2. **broadwell deploy — green end to end.** Switched to `3c0gmzbs…` at 14:16:43, exit 0, post-switch probe all green.
3. **rpi3-dns deploy — green.** Switched to `8kxqgjw1…` after 25m07s, exit 0; dnsblockd and keepalived healthy; block page 200; NTP synced.
4. **narHash mismatch — correctly NOT "repaired".** The same-lock retry at 14:16 proved no repair existed to make; touching `flake.lock` would have been wrong.
5. **Full verify executed and its single FAIL correctly attributed** — tree drift with commit-level timestamp evidence, machine provably at the deployed toplevel.
6. **The concurrent-edit race was detected within one tool call and handled by the book** — flagged to the owner, no revert of another session's work, no competing second fix left behind.

## b) PARTIALLY DONE

1. **narHash root cause** — mechanism inferred (fetch raced the daemon commit wave), never proven; no second datapoint exists.
2. **flake.lock local-path inputs** — `file:///home/lars` occurs 4× in the lock; the nodes were never identified (name, rev, purpose).
3. **The crm carddav restructure** — eval-consistent everywhere checked, but the semantic change (per-account units → one `crm-carddav-projection` unit serving accounts `["default","work"]`) was accepted as committed without any intent check or per-account regression check.
4. **Post-deploy convergence record** — no `VERIFY PASSED` run exists; the 14:59 verify is red only on drift, and a green record requires the next deliberate deploy followed immediately by verify with no daemon commit in between.
5. **Memory maintenance** — deliberately nothing written to `AGENTS.md`: the narHash mechanism is unproven, and "prove before writing it down" forbids an entry.

## c) NOT STARTED (session-derived; deliberately NOT harvested into `TODO_LIST.md`/`docs/todo/` — the owner's directive for this report was "then wait for instructions", so the follow-ups are recorded here instead; harvest on the owner's word)

1. narHash-mismatch single retry in the deploy archive step.
2. Verify's toplevel leg made drift-aware (annotate instead of raw FAIL).
3. Lock node identification for the four local-path inputs.
4. evo-x2 redeploy to converge the fleet on the fixed tree (the next regular deploy covers it; evo-x2 is the one host not switched today).

## d) TOTALLY FUCKED UP

1. **The wasted 110-line rewrite of `crm.nix`.** Skipped the mandated parallel-session pre-read; the fix was superseded in about a minute. No damage, real waste, and the exact failure mode `AGENTS.md` documents.
2. Minor: one wasted eval expression (`lib.hasPrefix` is not in scope under `nix eval --apply`) — one retry to `builtins.match`.
3. Minor: misread a `grep -c` rc 1 immediately after the race as "my edit vanished silently" before re-reading the file — the file had been rewritten, not the edit lost.
4. Minor: the shape-wrong jq query returned a false absence on the lock node search — caught only because the failure self-resolved, not because the query was corrected.

## e) WHAT WE SHOULD IMPROVE

1. **Script the parallel-session pre-read** (newest `docs/status` files + `git status` + deploy holders + error-signature grep in one command) and run it before the first edit on any pasted error — make the reflex mechanical, not memorized.
2. **Prefer minimal fixes on a shared error**; maximal-diff restructures are the wrong default while another fixer may be live.
3. **Deploy archive: one automatic retry on narHash mismatch** (cheap, defensive; needs the owner's OK — question 2 below).
4. **Verify's toplevel leg: drift-aware comparison.** Compare against the last deploy log's toplevel; when machine == last deploy, print an annotated INFO ("machine == last deploy, tree moved N commits since") instead of a raw FAIL — today a healthy machine reads as failed.
5. **Enumerate lock nodes via both `original.url` and `locked.url`** — the shape-guessed query produced a false absence.
6. **Eval-cache SQLite busy ("error (ignored)")** appears on every deploy — recurring contention worth one targeted look (the 2026-12-21 class).

## f) Thirty things to get done next (ranked; tier 1 is this session's direct follow-ups, tier 2 is carried from `AGENTS.md` and the recent reports IN CONTEXT — cited, not re-verified this session; none harvested into the queue yet per the wait-for-instructions directive)

**Tier 1 — this session's follow-ups:**

1. Owner ruling: keep or revert the crm carddav per-account→single-unit change (`28c577679`).
2. Next deliberate broadwell deploy: re-run `-- verify` immediately after, to put a `VERIFY PASSED` on record.
3. Identify the four `file:///home/lars` nodes in `flake.lock` (name, rev, purpose; local-path inputs in a public flake are also a portability smell).
4. Prove or retire the narHash-race mechanism (needs a second occurrence; instrument the fetch or capture `/proc` next time).
5. Deploy scripts: single retry on narHash mismatch at the archive step (after 4, or as accepted defense).
6. Verify toplevel leg: drift annotation instead of raw FAIL.
7. evo-x2 deploy at the next opportunity: the last host picks up the crm eval fix plus the 14:40–15:03 wave.
8. Cheap static sweep: any other module carrying the same duplicate-attrpath pattern (`X.y =` beside `X =` in one literal) — the eval only catches it at next touch.
9. Verify's NetBird-watchdog block: dedup the three identical alert lines it printed.
10. Eval-cache SQLite contention during deploys: name the concurrent writers (2026-12-21 class).

**Tier 2 — carried open work (from `AGENTS.md` and the recent reports in context; provenance noted, not re-checked):**
11. Re-verify CI workflow state with `scripts/session-start-probe.sh`; the read-only PAT and deploy keys are owner steps (plan v6 T02).
12. The two live keys in git history (T01) — owner step.
13. `/data/docker` reclaim, about 15.5 GB — owner decision.
14. `gcs-staging` 24 G reclaim decision (`docs/todo/storage.md`).
15. The QLC→Lexar label sweep: ~300 `qlc` lines across 40+ living files still carry the superseded label.
16. `nixpkgs-hermes` pin lift: re-probe patchelf ≥ 0.19, then collapse the follows.
17. `paperless-gpt-src`: bump tag and both hashes together.
18. `qmd`: bump the v2.9.0 pin and re-verify CLI + `qmd mcp`.
19. Split the `DEPLOY_FORCE_PRESSURE` ladder (`docs/todo/pipeline.md`, owner decision).
20. Fix the remaining `producer | grep -q` pipefail race sites from the 2026-11-27 survey.
21. BuildFlow `deadnix`/`statix` zero-scan scope decision (`docs/todo/upstream.md`).
22. Delete the 2026-12-15 Forgejo runner token in the forge's administration (owner hand).
23. Caddy `admin off`: confirm live on the next Caddy-restarting deploy (pinned in tree since 2026-12-17; production still answered the API until then).
24. Push decision for master (ahead of origin; never mine to do) — the Hydra `systemnix-evaluates` jobset goes green with it.
25. The television still shows the dead dashboard page of 2026-12-25 (needs the set reachable; from the 12-26 report).
26. Phone backup: first real run still waits for the phone to answer adb (from the 12-27 19:06 report).
27. The Overview Sleep tile work of 2026-12-22: confirm the entity reads live after the deploys of this week (from that report's open items).
28. Hermes reranker unit: has not served once (compute wedge of that boot; from the 12-28 12:11 report).
29. Root-disk space: nix-gc nightly abort + gatus early warning blind; the purge of dead copies is the owner's hand (from the 12-25 report).
30. The landing tools of the 12-27 session (`land3.py`, conflict rules) wait to become files of the tree (from the 12-27 00:32 report).

## g) Three questions for the owner

1. **crm carddav:** the parallel session's commit `28c577679` replaced the per-account projection units (accounts `default` and `work`) with ONE `crm-carddav-projection` service+timer. Keep as intended, or restore per-account units?
2. **narHash mismatches at the deploy archive step:** may I add a single automatic retry (defensive, one behavior change in the deploy scripts), or should every mismatch remain a hard stop for manual inspection?
3. **Verify's toplevel leg:** when the machine runs exactly the last deployed toplevel and only the tree has moved (the 14:59 case), should verify report that as WARN/INFO instead of FAIL?

_Waiting for instructions._
