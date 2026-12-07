# SystemNix status 2026-12-07 11:30: Helium passkeys plan executed to "fix in tree, not deployed"

**Scope line.** This report covers ONE session: the execution of the approved plan `docs/planning/2026-12-06_20-22_SUPERB-helium-passkeys-policy-fix-vault-reachability-and-regression-pins.md` from its start at 22:16 on 2026-12-06 (`scripts/session-start-probe.sh`) to 11:30 on 2026-12-07, run as a manager session that dispatched Z.ai subagents (one item per prompt) and ran single verification commands itself. It describes `git rev-parse --short HEAD` = `ff64a297e` (run at 11:33, tree clean, master 4 ahead of origin).

**Verified in this session (command and result):**

| Claim | How it was verified |
| --- | --- |
| The policy fix renders `{"settings":{"passkeys":true,"passkeysFallback":true}}` under the extension id | `nix eval --raw '.#nixosConfigurations.evo-x2.config.environment.etc."chromium/policies/managed/extra.json".text'` in worktrees at 03:12 (base `248dd3ab6`), 06:10 and 11:16:39 (current HEAD in `wt-post`): rc=0, same JSON each time |
| The Local Network Access entry renders `192.168.1.200/32=public` | same eval on `dnsblockd-lna.json`: `{"LocalNetworkAccessIpAddressSpaceOverrides":["192.168.1.200/32=public"]}` (06:10, 06:32) |
| The entry-shape rule rejects exactly the bad forms | `nix eval --json --expr` unit test of the regex on 7 samples: `[false,true,true,true,true,true,false]` (06:10) |
| The shared tree's evo-x2 toplevel evaluates WITH the fix and both assertions | `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` on the shared tree at 07:14:50 (`ba353c42b`): rc=0 |
| Both assertions fire on the old shape and stay quiet otherwise | harness run in `wt`, 4 legs: `PASS [passkeypolicy/policy-wrapper-readded]`, `PASS [passkeypolicy/comment-control]`, `PASS [lnaformat/bare-ip-readded]`, `PASS [lnaformat/comment-control]`, twice `2 passed, 0 failed` (subagent report 07:5x, verbatim lines quoted in its 5-line report) |
| The harness file is syntactically clean | `bash -n scripts/negative-test-lints.sh` OK and `shellcheck -S warning` rc=0 on the shared tree at 07:5x |
| The new flake check is green on the fix and red on the wrapper | `nix build --impure --no-link --print-out-paths --expr '(builtins.getFlake "path:…/wt-check").checks.x86_64-linux.browser-policy-guards'`: exit 0, `/nix/store/7l6mqv18b218913b4p90nnqvd7zg7vrb-browser-policy-guards`; with the wrapper mutated back the builder prints `browser-policy-guards: the rendered browser policies are wrong: {"passkeys":null,"passkeysFallback":null,"rejectedLnaEntries":[],"wrappedExtensions":["oboonakemofpalcgghocfoadofidjkkk"]}` (subagent report 11:2x) |
| The new check file is in the pinned formatter's layout | `nix fmt -- flake/parts/checks/browser-policy-guards.nix` in `wt-check` after `git add -N`: `formatted 1 files (1 changed)`, parse OK afterwards (11:27). NOT rebuilt after that run |
| The collector derivation builds with the three new lines | `nix build --no-link --print-out-paths '<drv>^*'`: `/nix/store/6nl511ivr4j396av2swn5x5x95wscs42-system-health-metrics` (subagent report 11:2x); jq fixture test `fixture-ok.json rc=0`, `fixture-wrapper.json rc=1` |
| The Gatus check renders once | eval on `wt-obs`: `total` 331, one endpoint named "Helium Passkey Policy" in group "Monitoring" (subagent report 11:1x) |
| The Helium wrapper builds without the dead flag | `nix-store --realise` of `/nix/store/vmmp0chrzvbh2vrnkapcyb6vzvq5zsxv-helium.drv`: `/nix/store/z73z56ak45snfc67f3fhxlky7hwawj6f-helium`, `grep -c WebAuthenticationHybridTransport` = 0 (subagent report 07:5x) |
| Helium reads `/etc/chromium/policies` only | evidence note `/home/lars/.cache/helium-passkeys/policy-dir-evidence.md` (98 lines): `policy_paths.cc` lines 15-23 at tag 158.0.8127.88, binary strings |
| The upstream premise holds and the issue is a known one | draft `/home/lars/.cache/helium-passkeys/upstream-draft-keepassxc-browser-trigger-unlock.md` (101 lines): `passkeysRegister` line 626 and `passkeysGet` line 662 at `develop` `25809b53d8`; canonical open issue `keepassxreboot/keepassxc#10471` |
| Live Helium version | `helium --version` at 07:2x: `Helium 0.22.6.1 (Chromium 158.0.8127.107)` |
| Nothing was deployed | `readlink /run/current-system` = `/nix/store/pf53kp2sy6f23ag4xnqjd35vr3b5ycy2-…`, newest profile link `system-1041-link` (11:33); last deploy log `/var/log/systemnix-deploys/2026-12-07_11-02-42.log` ends `deploy exited code=1 at 2026-12-07 11:13:32 after 650s` |

**NOT verified in this session, and why:**

- The live policy file was not read today. Its content (`['policy']` under the extension id) was last read on 2026-12-06 at 19:49; no deploy happened since, so it is presumed unchanged.
- No `chrome://policy` read on any profile today. All browser evidence is from 2026-12-05 and 2026-12-06, on Helium 0.22.5.1 (Chromium 158.0.8127.88). The installed browser has since moved to 0.22.6.1 (158.0.8127.107). The fix is NOT yet proven on the installed build.
- The worktree results of section b were produced by subagents. I read their diffs for three of them (assertion files, wrapper flag) and ran my own evals on the assertion worktrees; I did not re-run the collector build, the Gatus render or the check build myself.
- Why the NAR hash mismatch in the first worktree expected `sha256-b8fuh90f…` was not found (see d5).
- Which module carries the assertion with `message = null` was not located (see d3).
- Why my own deploy helper (fired 08:14) stopped was not read: its background job was gone when I looked at 11:07. Its last log lines are `waiting: tree dirty (1 entries)` up to 08:45.
- Costs of the subagent runs after 11:07 are not included (the last `agent_status` I read was at 11:07).
- Nothing outside this plan was examined. Four items I noticed in passing (the invalid pin-audit store path, the pim-sync audit failure, the media-atlas eval outages, the red CI runs) are reported as seen, not diagnosed.

**Related:** the plan above; the evidence report [status 2026-12-06 07:52](./2026-12-06_07-52_helium-passkeys-policy-inert-3rdparty-policy-wrapper-root-caused-ab-proven-keepassxc-chain-gaps-status-self-review.md).

---

## Verdict

The two browser policies are fixed and guarded in master, and nothing is live. Both fixes, both eval-time assertions and their four negative-test legs are committed (`41868151b`, `bd76cdef6`, both daemon sweeps with heuristic messages). The evo-x2 toplevel evaluates green with them. The deploy that would make them live did not happen: my helper ended without firing, and another session's deploy aborted in its pre-deploy battery at 11:13. The second wave (flake check, collector lines, Gatus check, four cleanup edits) is finished and verified in detached worktrees and not ported. Every task behind an owner gate (O1 to O6) is untouched.

Plan tasks by state at 11:30:

| Task | State |
| --- | --- |
| T01 policy shape fix + assertion | in master, proven |
| T02 negative legs | in master, 4 PASS |
| T03 commit, deploy, live proof | in master; NOT deployed; live proof and row ticks open |
| T04 owner ceremony | not started (owner) |
| T05 LNA format + assertion | in master, proven |
| T06 LNA negative leg | in master, 2 PASS; live read open |
| T07 render-pin check | done in `wt-check`, not ported |
| T08 docs truth pass | not started (waits for the deploy) |
| T09, T10, T11 | not started (owner gates O1, O2) |
| T12 chain observability | done in `wt-obs`, not ported; count re-stamp open |
| T13 upstream draft | draft done; filing is the owner's (O3) |
| T14, T19 | not started (owner gates O4, O5) |
| T15 extension id constant | done in `wt-post`, not ported |
| T16 dead MV2 policy | done in `wt-post`, not ported |
| T17 dead hybrid flag | done in `wt-clean`, not ported |
| T18 policy-directory twin | evidence done; emission dropped in `wt-post`; the render test that still asserts the twin is being updated |
| T20 close-out | this report; rows, marker and push open |

---

## a) FULLY DONE

Nothing is fully done in the plan's sense (the done bar requires the fix live and used once). What is complete and verifiable in master:

1. **Plan marker.** `**EXECUTING**` written and committed in `6666002f8` (22:37).
2. **T01: policy shape fix and eval-time assertion** (`41868151b`).
   - `platforms/nixos/system/configuration.nix`: the value sits at `"3rdparty".extensions."oboonakemofpalcgghocfoadofidjkkk".settings`, comment rewritten.
   - `modules/nixos/desktop/browser-policies.nix`: `wrappedExtensionPolicies` binding, option description, `config.assertions` entry whose message starts `browser-policy-shape: a "policy" wrapper sits under "3rdparty".extensions for: …`.
   - Evidence: the JSON eval in the scope table; the two `passkeypolicy` legs.
3. **T05: Local Network Access format and entry-shape assertion** (same commit).
   - `platforms/nixos/system/dns-blocker-config.nix`: `"${blockIP}/32=public"`.
   - `modules/nixos/services/dnsblockd-cert-trust.nix`: description with both accepted shapes, `config.assertions` entry whose message starts `dnsblockd-lna-shape: …`.
   - Evidence: the JSON eval, the regex unit test, the two `lnaformat` legs.
4. **T02 and T06: negative-test legs** (`bd76cdef6`). New section in `scripts/negative-test-lints.sh` (lines 852-870 in the worktree diff): groups `passkeypolicy` and `lnaformat`, one fail leg and one comment control each.
5. **T18.1: policy directory evidence.** Note under `~/.cache/helium-passkeys/` (the repo's cache directory, not `/tmp`).
6. **T13.1 to T13.3: upstream draft.** Same directory. The premise is true at upstream HEAD, and the issue is already open upstream (`keepassxreboot/keepassxc#10471`, milestone v2.9.0), so the draft is a comment on that issue, not a new issue.

## b) PARTIALLY DONE

| Item | What works now (evidence) | What remains | Blocker | Effort |
| --- | --- | --- | --- | --- |
| T03 deploy and live proof | fix and assertions in master, toplevel eval green (07:14) | fire a deploy, read the live files, throwaway-profile `chrome://policy` on the installed Helium 0.22.6.1, tick the two fix rows on both surfaces | the deploy lane: my helper ended without firing; the 11:02 deploy of another session aborted | S once the lane is free |
| T07 render-pin check (`wt-check`) | green build, red build with a readable report, formatter run | port new file + `flake.nix` line 1910 in ONE batch with `git add`; rebuild once after the formatter run | not attempted (one port wave planned) | S |
| T12 collector lines (`wt-obs`, `system-health.nix` 2077-2107) | derivation builds, fixture test | port; after the deploy read the three lines in the textfile | same | S |
| T12 Gatus check (`wt-obs`, `gatus-config.nix` 1380-1398) | renders once, unique | port; re-stamp the endpoint count in README and `docs/DOMAIN_LANGUAGE.md` against the live count (`checks.doc-counts`) | same | S |
| T16 dead MV2 policy (`wt-post`) | render lacks `ExtensionManifestV2Availability` | port; after the deploy confirm the row is gone in `chrome://policy` | same | S |
| T17 dead hybrid flag (`wt-clean`) | wrapper builds, flag absent | port; after the deploy confirm the running command line and the hybrid capability | same | S |
| T18.2 dead policy-directory twin (`wt-post`) | `environment.etc` lists only `chromium/policies/managed/…` | port together with the updated `tests/test-dns-blocker-render.nix`; after the deploy confirm `/etc/helium/policies/managed/dnsblockd-lna.json` is gone | the render test still asserts the twin; a worker is updating it | S |
| T15 extension id constant (`wt-post`) | render byte-identical apart from the removed MV2 key (`cmp` after deleting that key on both sides); the Linux native-messaging manifest renders the shared id; the literal now exists only in `lib/extension-ids.nix` | port four files with `git add` for the new one | not attempted | S |
| Formatting of the worktree files | check file formatted | the other changed files in `wt-obs`, `wt-clean`, `wt-post` were not formatted: my command had a syntax error and ran nothing | not attempted | S |
| Plan T20 close-out | this report | row ticks, CHANGELOG, plan marker, push | waits for the deploy | M |

## c) NOT STARTED

- **T04 owner ceremony** (gate O6): new Helium, `chrome://policy` in the main profile, one Pocket ID login through the KeePassXC dialog, a second Pocket ID passkey into the vault.
- **T09 vault settings** (gate O1), **T10 autostart** (gate O1), **T11 Quick Unlock polkit action** (gate O2). These are the owner's posture decisions; I prepared no code for them.
- **T13.4 filing** (gate O3): owner posts the drafted comment or waits for v2.9.0.
- **T14 second Pocket ID authenticator and passkey import** (gate O4), **T19 macOS parity** (gate O5).
- **T08 docs truth pass**: CHANGELOG entry, `docs/agents/desktop.md` bullet, `AGENTS.md` bullet, `FEATURES.md` row, the "Managed extension policy" glossary term, an annotation on the 2026-10-05 report. The docs still describe the policy as inert, which is true for the live host until the deploy.

## d) TOTALLY FUCKED UP

1. **The fix is not live, 16 hours after the plan was approved.** Current generation is still `system-1041`. Severity: the feature the plan exists for (KeePassXC passkeys in Helium) still does not work for the owner. Root cause: no completed deploy. My helper fired at 08:14, waited for a clean tree and had stopped by 08:45 without deploying; I did not notice until 11:07. Another session's deploy at 11:02 aborted with rc=1 in its pre-deploy battery (flake check, evo-x2 eval, dry-run exit 102 on a moved tree, sops gate, PapDashboard federation eval). Mitigation: fire the helper again when the tree is cold.
2. **Hand-made commits cannot pass the pre-commit hook today.** Two independent failures, both outside this plan: `nix flake check --no-build` dies with `path '/nix/store/zwi5wxlvy1hmq4s105ikdxk0cp8w1dvv-flake-input-pin-audit' is not valid` (seen 06:55), and `scripts/audit-textfile-tmp.sh` fails on `modules/nixos/services/pim-sync.nix` (`mktemp'd .prom tmp without EXIT trap`, seen 08:0x). Severity: every hand-made commit is refused, while the auto-commit daemon commits without hooks. My fix and my negative legs reached master unvalidated that way. Mitigation: none taken; the two owning sessions must fix their parts.
3. **An assertion in the evo-x2 config has `message = null`.** Any expression that reads all assertion messages dies with `cannot coerce null to a string: null` (seen 06:10 in three evals). If that assertion ever fails, the eval error will be that crash instead of a message. Module not located. Severity: medium, pre-existing.
4. **My own verification briefs were wrong in six places** and cost round trips: the `--apply` filter for the assertions (crashed on item 3, and my guarded retry crashed too), a mandated file that did not parse (`lib.mkIf cond let … in {…}` needs parentheses), a sed pattern with two dots, `inherit (settings) …` that made the red run throw instead of reporting, `nix build --expr` on an `ExecStart` string, a `^echo` grep anchor. Workers caught all six. Severity: about one hour of subagent time.
5. **A NAR hash mismatch I cannot explain.** In a worktree at `f7c05ad19` every eval failed with `NAR hash mismatch in input '…LarsArtmann/media-atlas?…rev=efe260f1…', expected 'sha256-b8fuh90f…' but got 'sha256-Zxikik2618…'`, while the worktree's `flake.lock` and `nix flake metadata` both said `Zxikik2618…`. The expected hash appears in no committed `flake.lock` (`git log -S` found nothing). It disappeared after I recreated the worktree at `248dd3ab6`. Severity: unknown; it will bite the next stale worktree.
6. **The shared tree's evo-x2 eval was broken twice by another session's `media-atlas.nix`:** a parse error (fixed in `03a127ad5` at 23:52) and an infinite recursion at lines 65 and 868 (committed 01:29 in `97e5d63b2`, green again on `56702bc9f` at 03:12). Severity: hours in which no proof could run on the shared tree.
7. **Both Z.ai subagent pools ran into five-hour usage limits three times.** Eight subagent runs died mid-item (flash at about 03:20 and 08:45, glm-5.4 at about 05:10). Their edits survived on disk; their verification had to be resumed. Severity: about four hours of waiting across the session.
8. **The browser evidence is one build behind.** It was gathered on Helium 0.22.5.1 (Chromium 158.0.8127.88); the installed browser is 0.22.6.1 (158.0.8127.107). Same Chromium major, so the loader behaviour should hold, but that is an inference until the live probe runs.

Also noted, not diagnosed: the session hook reported `5 of the last 5 runs are not green` for CI (latest run 47782361997, Nix flake check, 2026-12-07T08:39:20Z). A red workflow is not a gate.

---

## Self-review: what I forgot, what I could have done better, what I can still improve

**Forgotten**

- I never recorded the outcome of my own deploy attempt. I fired it in a background job and lost the handle; the next thing I knew about the deploy lane was another session's aborted attempt.
- I did not update any row, doc or CHANGELOG when the fix reached master at 06:58. The repo's docs and rows still read as if nothing had happened.
- I did not format the worktree results before planning the port. `nix fmt` also cannot see an untracked file; it formatted nothing until I ran `git add -N` in the worktree.
- I left seven worktrees under `~/.cache/helium-passkeys/` and did not say so in any row.
- I planned to record the generation and deploy log name in the task (T03.8). There is no generation to record, and I did not write that down either.

**Could have done better**

- Deploy order. The shared-tree toplevel eval was green with the fix at 07:14. I should have fired the deploy then and done the negative legs and the check during the build. Instead I finished the proof work first, ported the harness, waited seven minutes for a hook that refused the commit, and fired at 08:14.
- Committing under the daemon. I ported and then started a commit whose hook runs five to seven minutes. The daemon swept both batches first, so the two commit messages I wrote were never used and the changes carry heuristic ones.
- Briefing. I wrote six defective snippets into worker briefs. Every one was checkable in a scratch file in under a minute before dispatch.
- Pool management. After flash died a second time at about 08:45 I resumed only one worker as a probe. All three could have moved to glm-5.4 at 11:07 without waiting for a nudge, and at 06:04 the same.
- Verification detour. When the assertion filter crashed I wrote a second filter with the same crash instead of getting the trace once. The harness legs were the better proof all along.
- A malformed one-liner (`do do nix fmt`) and a brief that contained a command followed by "do NOT run that command".

**Can still improve**

- One port wave, then one deploy, then the live probe, then the docs and row ticks.
- Pre-run the hook legs myself (parse, shellcheck, the two failing audits) before every commit, so a hook refusal is never a surprise.
- Give every long background command a log file and read its last line before moving on.
- Keep at most two Z.ai workers in flight near a usage limit, and move a failed worker to the other model at once (its session is kept).

---

## e) WHAT WE SHOULD IMPROVE

| Pattern | Impact | Suggested fix |
| --- | --- | --- |
| A daemon that commits without hooks while the hook is red for everyone | unvalidated changes reach master continuously; my fix went in that way | fix the two hook blockers (d2), and add a nightly or deploy-time run of the hook's battery so a `--no-verify` commit is still validated once |
| Eval-time assertions proved only by hand | the proof is not repeatable | the pattern used here (assertion plus `eval_case` fail leg plus comment control) should be the default for every new assertion; it is already the repo's pattern, I just followed it late |
| Worker briefs with untested snippets | round trips, worker time | a short rule in AGENTS.md: parse every mandated Nix file and dry-run every mandated sed in a scratch copy before dispatch |
| Verification that reads every assertion message | crashes on the null-message assertion | locate it and give it a message; or make the module system's assertion list null-safe |
| Deploy lane shared by several sessions | two armed watchers plus aborted attempts | one deploy per wave, fired by whoever lands the last change, with the outcome written to the row |
| Z.ai subagent pools | three limit events in one session | keep two in flight, resume on the other model immediately, have workers write their edit to disk before any slow verification (that is why nothing was lost) |

## f) Up to 50 things to get done next

Harvest state for every item is in the last column. No new queue row was minted: this session's intake cap of three was spent while planning. Items without a row are recorded here for the next session.

| # | Task | Impact | Effort | Category | Harvest state |
| --- | --- | --- | --- | --- | --- |
| 1 | Deploy master (both fixes and assertions are in it) with `bash scripts/deploy-when-quiescent.sh --fire`; read the exit code, the profile anchor and the boot-entry line | Critical | S | Bug | rows exist: `TODO_LIST.md:1323`, `:481` (libraries `docs/todo/desktop.md:208`, `docs/todo/services.md:1362`) |
| 2 | Live proof after the deploy: `env jq` on `/etc/chromium/policies/managed/extra.json` (keys `["settings"]`) and on `dnsblockd-lna.json`; throwaway-profile `chrome://policy` on the installed Helium 0.22.6.1 (KeePassXC `settings` OK, LNA OK); kill leftovers by explicit PID, trash the profile | Critical | S | Bug | same rows |
| 3 | Tick the two fix rows on both surfaces once item 2 holds | High | S | Documentation | `TODO_LIST.md:1323`, `:481`; `docs/todo/desktop.md:208`; `docs/todo/services.md:1362` |
| 4 | Owner ceremony T04: `chrome://policy` in the main profile, one Pocket ID login through the KeePassXC dialog, a second Pocket ID passkey into the vault; then flip the FEATURES row | Critical | M | Feature | `TODO_LIST.md:1302`, `docs/todo/desktop.md:59` (`[blocked:user]`) |
| 5 | One port wave: check file and `flake.nix` line (T07), collector and Gatus check (T12), MV2 policy (T16), hybrid flag (T17), twin emission with its render test (T18), extension id constant (T15); `git add` the two new files in the same command; parse all; then one deploy | High | M | Quality | T15: `docs/todo/desktop.md:62`; T12: `TODO_LIST.md:1324`; T16, T17, T18 unrowed |
| 6 | Re-stamp the Gatus endpoint count in README and `docs/DOMAIN_LANGUAGE.md` against the live count once the check is ported (`checks.doc-counts`) | Medium | S | Documentation | part of `TODO_LIST.md:1324` |
| 7 | T08 docs truth pass: CHANGELOG entry plus a correction clause on the 2026-10-05 entry; `docs/agents/desktop.md` bullet; `AGENTS.md` bullet (state, evidence pointer, live version); `FEATURES.md` row; glossary term "Managed extension policy"; annotation on the 2026-10-05 report | High | M | Documentation | not harvested: cap spent |
| 8 | Correct the premise of the upstream decision row: the issue exists upstream (`keepassxc#10471`, v2.9.0) and the fix is two-step (flag plus waiting for `database-unlocked`), so the decision is "post the drafted comment or wait" | Medium | S | Documentation | `docs/todo/upstream.md:497` (needs the correction on the row) |
| 9 | Locate the assertion with `message = null` in the evo-x2 config and give it a message | Medium | S | Bug | not harvested: cap spent |
| 10 | Rebuild the missing `flake-input-pin-audit` output so the pre-commit `nix flake check --no-build` passes again (owner of `lib/flake-input-pin-audit.nix`) | High | M | Pipeline | not harvested: cap spent |
| 11 | Fix `modules/nixos/services/pim-sync.nix` (mktemp without EXIT trap) so `scripts/audit-textfile-tmp.sh` passes and hand-made commits work again (owner: the pim-sync session) | High | S | Pipeline | not harvested: cap spent |
| 12 | Explain the media-atlas NAR mismatch (d5) and write the cause into `docs/agents/nix-flakes.md` | Medium | S | Documentation | not harvested: cap spent |
| 13 | Write the briefing lessons into `docs/agents/desktop.md` or AGENTS.md: test mandated snippets; `nix fmt` needs `git add -N` for untracked files; `lib.mkIf cond let` needs parentheses; build a script derivation through its drv path | Medium | S | Documentation | not harvested: cap spent |
| 14 | T09 and T10: vault lock settings and autostart, once O1 is answered | High | M | Feature | `docs/todo/desktop.md:210` |
| 15 | T11: register the Quick Unlock polkit action, once O2 is answered | Medium | S | Feature | `docs/todo/desktop.md:211` |
| 16 | T13.4: owner posts the drafted comment on `keepassxc#10471` or decides to wait for v2.9.0 | Medium | S | Upstream | `docs/todo/upstream.md:497` |
| 17 | T14: second Pocket ID authenticator, passkey import decision | High | owner | Security | `docs/todo/desktop.md:64`, `:65` |
| 18 | T19: macOS passkey parity decision | Low | owner | Feature | `docs/todo/desktop.md:66` |
| 19 | After the T18 deploy: confirm `/etc/helium/policies/managed/dnsblockd-lna.json` is gone | Low | S | Cleanup | part of item 5 |
| 20 | After the T17 deploy: confirm the running Helium command line lacks the dead flag and the capability probe still reports hybrid | Low | S | Cleanup | part of item 5 |
| 21 | After the T12 deploy: read the three new lines in the system-health textfile and see the Gatus check green | Medium | S | Monitoring | `TODO_LIST.md:1324` |
| 22 | Annotate the eval-check rows: the eval-time assertion plus the new check supersede the planned `extendModules` probe | Low | S | Documentation | `TODO_LIST.md:1320`, `docs/todo/desktop.md:61` |
| 23 | Annotate the decrypt-overlay battery row: the LNA format fix is in tree | Low | S | Documentation | `docs/todo/services.md:822` |
| 24 | Update `docs/agents/desktop.md` and AGENTS.md with the installed Helium version (0.22.6.1, Chromium 158.0.8127.107) | Low | S | Documentation | part of item 7 |
| 25 | T20: final row pass on both surfaces, plan marker to EXECUTED only when the gated tasks are done or closed with an answer, push (master is 4 ahead of origin at 11:33) | High | S | Documentation | close-out of the plan |
| 26 | Remove the seven worktrees under `~/.cache/helium-passkeys/` once everything is ported | Low | S | Cleanup | none needed |
| 27 | Read the CI run 47782361997 once to see whether the red `nix flake check` is the invalid pin-audit path (item 10) or something else | Medium | S | Pipeline | not harvested: cap spent |

## g) Questions I cannot answer myself

1. **Vault posture (gate O1, blocks T09 and T10).** When a web page asks for a passkey, KeePassXC must be running and unlocked. Today it is started by hand and locks after 15 minutes idle. Which do you want: (a) start KeePassXC at login and never lock it while the session lasts (one extra prompt after login, which you removed once on 2026-10-06), (b) start at login and lock after a longer idle time (how many minutes?), or (c) keep today's manual start and open the vault by hand before a passkey ceremony?
2. **Quick Unlock (gate O2, blocks T11).** Register KeePassXC's polkit action so your desktop password can unlock the vault through its button? It restores a shipped feature that does nothing until you click that button, and it is a security posture choice, so I did not apply it.
3. **Second authenticator and import (gate O4, blocks T14).** Pocket ID currently relies on one passkey. Do you want to register a second one on a hardware key or the phone, and should existing passkeys be imported into KeePassXC? I cannot register or inspect your authenticators.

Also open, lower priority: whether to post the drafted comment on `keepassxc#10471` now or wait for v2.9.0 (O3), and whether the MacBook should get the same passkey policy (O5).

---

## State at report time

- Running workers: one, in `wt-post` (the render-test update for the dropped twin). Its result is not in this report.
- Deploy lane: one watcher of another session is armed (`--log ~/.cache/deploy-watch/20261207_0939_fire.log`); no deploy is running; the last attempt aborted at 11:13.
- Worktrees under `~/.cache/helium-passkeys/`: `wt`, `wt-lna`, `wt-probe`, `wt-check`, `wt-clean`, `wt-obs`, `wt-post`.
- Worktrees hold unported, verified edits: `wt-check` (T07), `wt-obs` (T12), `wt-clean` (T17), `wt-post` (T16, T18, T15; the render test in flight).
- The plan marker reads EXECUTING. The plan file was not otherwise edited.
