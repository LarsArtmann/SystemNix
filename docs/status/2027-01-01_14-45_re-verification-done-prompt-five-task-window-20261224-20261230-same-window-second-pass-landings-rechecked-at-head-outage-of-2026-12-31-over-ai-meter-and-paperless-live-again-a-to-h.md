# Re-verification of the done prompt for the five-task window of 2026-12-23 to 2026-12-31: the landings of the report of 2026-12-31 07-46 rechecked at HEAD and on the host, the outage of the 31st is over and ai-meter with Paperless is live again — a to h

**Created:** 2027-01-01 14:45 CET (skeleton, commit `3e02a1793` on `2928ddaec`), filled in place 14:53 to 15:10 CET · the status reporter of the queue's done prompt (task `000001a2c98ba4554b7befc489b700000000`), its ninth claim · every line of HEAD below is `3e02a1793` unless a commit is named.

> **Read this first on a resume.** This file was committed as a skeleton of eight placeholders at `3e02a1793`. It is filled: no placeholder line remains. A reader who finds a section that still says it is a placeholder is looking at the skeleton commit, not at this text.

**Why a re-verification and not a second full report.** The dispatch-time window dedup found a SAME-WINDOW report: [the done-prompt report of 2026-12-31 07-46](./2026-12-31_07-46_done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-caddy-wedge-error-page-headers-drive-ingest-fixture-canary-bounced-turso-known-red-miniflux-gate-proof-paperless-apply-ai-workflow-full-status-self-review.md) names the five task ids of this window (`…f8a2b961…`, `…2a64848a…`, `…2b32d9ac…`, `…2bb28f9d…`, `…2c713e5f…`) and was written by an earlier claim of the same done-prompt task (its claim of 2026-12-31 07:42:33). So sections a) to d) are satisfied by citation to that report; this pass re-greps its headline landings at HEAD, re-reads the live state, reads band drift fresh from the journal, and records the double dispatch as a finding.

**Provenance.** Sources: the earlier report, read first; the three closeouts it cites (not re-read: their content stands in that report); the queue journal, dumped once to `~/.cache/tq-reverify-2027-01-01/facts.txt` (44,346 facts at 14:44); the tree at HEAD (`rg`, `sed -n`); the live host between 14:43 and 14:50 CET (`busctl` unit properties, `ss`, the journals of six units, the live unit files under `/etc/systemd/system`, `/health` over raw TCP, `readlink` of the profile and the running system); and the two reports that followed the outage, [the 08-41 report](./2026-12-31_08-41_ai-meter-start-limit-paperless-ai-missing-key-mint-restart-trigger-cmp-path.md) and [the 10-19 report](./2026-12-31_10-19_orphaned-switch-to-configuration-freed-calm-gate-non-boot-wait-fixed-gen-1104-live-ai-meter-page-empty-diagnosed-as-io-storm-dashboard-retry-loop-full-status-a-to-h-and-self-review.md) (its item 3).

## a) FULLY DONE

**By citation.** The earlier report's a) stands: tasks A (the whole-TLD gate, the TLS wedge named and made visible, the error pages carrying the edge's headers), B (the mail canary, the Pocket ID mail failure signal, the polkit probe recorded live), C (the drive-ingest legs 7d and 7e with their negative legs, the Turso check truthful and known-red), D (the Miniflux gate-proof block and its two negative hosts) and E (the paperless "Apply AI suggestions" workflow in tree, disabled behind gate A4) are landed. This pass re-grepped each headline landing at HEAD; **all are green**:

- **A 1, the whole-TLD gate:** `modules/nixos/services/dns-blocker.nix:844` (`singleLabelKeys`), used at `:233`, `:289` and `:1513`; `scripts/lib/dns-blocker-single-label-gate.sh`; `flake/parts/checks/dnsblockd-guards.nix:179` (`checks.dnsblockd-single-label-gate`); six `dnssinglelabel` hits in `scripts/negative-test-lints.sh`. GREEN.
- **A 2, the TLS wedge:** `modules/nixos/services/gatus-config.nix:613` ("Caddy TLS Handshake (the wedge)"; the earlier report cited `:592` at `c1f2b84f6`, the line moved, the check stands); the draft `docs/drafts/2026-12-23_caddy-tls-wedge-after-rejected-load-issue.md`; the runbook section at `docs/services/caddy.md:478`. GREEN.
- **A 5, the error-page headers:** `modules/nixos/services/caddy.nix:329` (`securityHeaderLines`), `:353` (`errorRouteHeaders`), `:914` (the `admin off` assertion). GREEN, line numbers unchanged.
- **B:** the six files (`scripts/mail-relay-canary.sh`, `scripts/mail-relay-canary-metrics.sh`, `scripts/test-mail-relay-canary.sh`, `scripts/pocket-id-mail-failures-collector.sh`, `scripts/test-mail-relay-verdicts-collector.sh`, `modules/nixos/services/pocket-id-mail-failures.nix`); the selftests at `flake/parts/checks/selftests.nix:1135` (`pocket-id-mail-failures-selftest`) and `:1159` (`mail-relay-canary-selftest`; the earlier report cited `:1148`). GREEN.
- **C:** legs 7d and 7e at `scripts/test-drive-paperless.sh:362-373` (a dead Immich ping exits 1 with the one-pipeline message); the `driveingest` group in `scripts/negative-test-lints.sh` (nine hits); `flake/parts/checks/fixtures-drive-ingest.nix`. GREEN.
- **D:** the gate-proof block of `docs/services/miniflux.md`; `tests/test-miniflux.nix:188-190` (`ssoonly`, `nooidc`); `docs/services/paperless.md:73` (the "mail wiring" row). GREEN.
- **E:** `modules/nixos/services/paperless.nix` (`llmUpstream` at `:60` and `:68`, the workflows block from `:257`, the provisioner's `ensured_workflows` count); `tests/test-paperless.nix:417` (step 12b); `platforms/nixos/system/configuration.nix:1137` (the `paperless-ai` client). GREEN.

**Landed since the earlier report (verified in this run, tree and live):**

- **The outage of 2026-12-31 is over.** ai-meter and the four Paperless units were recovered at 2026-12-31 08:36:42 by a restart of the key mint on the loaded unit, 1 h 41 min after the first failed start (the 08-41 report). Read at 14:46 today: `ai-meter.service` `active/running` since 12:06:26 and `127.0.0.1:8107` answering `{"status":"ok"}`; `paperless-task-queue`, `paperless-scheduler` and `paperless-consumer` `active/running` since 01:32:32; `paperless-web` since 12:09:58; `paperless-dashboard-provision` `active/exited`, its last run `Finished` at 12:10:06; `paperless-facts-sync` `inactive/dead` since 14:19:44 (a oneshot between its runs, not read further). The host runs generation 1109, built from `2928ddaec`, anchored: the profile, the newest `system-N-link` and `/run/current-system` agree.
- **The mint re-runs at a switch:** `modules/nixos/services/ai-meter.nix:890` (`systemd.services.ai-meter-keys.restartTriggers = [ mintScript ]`, commit `056a1c7a1` of 2026-12-31 08:38). LIVE: `/etc/systemd/system/ai-meter-keys.service` line 7 carries `X-Restart-Triggers=/nix/store/4pvkycr9fgp5526fcy7320ykw0l98mik-X-Restart-Triggers-ai-meter-keys`; `ai-meter.service` carries `Requires=ai-meter-keys.service` and `After=… ai-meter-keys.service`. The unit's journal shows the mint `Finished` and the proxy `Started` in the same second at each of the six switches since the recovery (2026-12-31 09:34:43, 10:52:58, 18:39:45, 20:44:42; 2027-01-01 02:44:18, 12:06:26), the mint's line first.
- **`cmp` is on the mint's PATH:** `ai-meter.nix:474` (`pkgs.diffutils` beside `pkgs.coreutils`). LIVE: the mint's journal since 2026-12-31 08:30 holds no `cmp: command not found` line over its six runs.
- **The live read the earlier report owed (its b) #1):** the provisioner's done line reads `ensured_workflows=1 workflow_skipped=0` at 2026-12-31 09:39:24, its first finished run after the recovery (it created the workflow), and `ensured_workflows=0 workflow_skipped=1` at 2027-01-01 12:10:06 (the workflow exists; create-only). Six finished runs since the switch.

## b) PARTIALLY DONE

1. **Row `TODO_LIST.md:4299` (a changed client list must re-run the key mint before the proxy restarts).** The ordering is live and observed at six switches (a)). The row's pin is open: `tests/test-ai-meter.nix` names neither `restartTriggers` nor `diffutils`, and no VM leg adds a client between two generations. Left open.
2. **Row `TODO_LIST.md:4300` (`cmp` is not on the mint's PATH).** The PATH is repaired and live (a)). The row's other two asks are open: the persistent branch still reads `! cmp -s …` (the `persistentMint` text of `ai-meter.nix`), so a missing binary would still read as "different", and no selftest runs the built script's persistent branch. Left open.
3. **The earlier report's b) #2 (the three Nix files of task E carry no hook verdict; row `TODO_LIST.md:4302`).** Still open. `modules/nixos/services/paperless.nix` changed once since (`c21938f04`, 2026-12-31 20:27) and `platforms/nixos/system/configuration.nix` twice (`547450eae`, `9d5734bf1`, 2027-01-01 02:09 and 02:21), all daemon commits; no format or lint pass over the three is on record, and this pass ran none.
4. **Unchanged, by citation of the earlier report's b) #3 to #6:** the CI deploy key (`TODO_LIST.md:508`), the Observable imports push (`:510`), the polkit owner part (`:635`), the relay question (`:846`), the Turso library entry (`docs/todo/services.md:1552`), E item 4.
5. **Row `TODO_LIST.md:4301` (the two deploy-gate legs).** Open: `scripts/deploy.sh` reads `configurationRevision` only through `scripts/lib/rollback-gate.sh:39` (no `-dirty` refusal), and `scripts/pre-deploy-check.sh:453` still prints `warn "$FAILED failed unit(s) — review before deploying"`. Both scripts were changed by other sessions after the earlier report (`e6b32db84`, `5a26c5d3a`, `f42d4e7da`); neither leg is among the changes.

## c) NOT STARTED

By citation of the earlier report's c), each re-read at HEAD where a file answers:

- The Caddy TLS wedge upstream issue: the draft exists, nothing shows it filed (question row `TODO_LIST.md:4307`).
- The Caddy watchdog decision and the read of Caddy's `main` (library rows; no move read in this pass).
- Row `TODO_LIST.md:4303` (the `paperlesswf` negative legs): `scripts/negative-test-lints.sh` holds no `paperlesswf` group.
- Row `TODO_LIST.md:4304` (the two library twins): `docs/todo/services.md:143` (hermes re-size) and `:1552` (the Turso live read) still read `- [ ]`; the libraries are outside the done prompt's scope list.
- B's relay: the canary's only verdict is still the bounce of 2026-12-28 00:17:48 (`verdict=bounced … status=bounced`, the unit `Failed with result 'exit-code'`); its timer is weekly, the next run is due 2027-01-04 00:00.
- A DOMAIN_LANGUAGE entry for `llmUpstream` and "AI suggestions" (the earlier report's f) #9): `docs/DOMAIN_LANGUAGE.md` as loaded in this session holds neither term; outside this pass's scope list.

## d) TOTALLY FUCKED UP

### 1. The outage of 2026-12-31 (the earlier report's d) #1) is over: 1 h 41 min, recovered forward, both defects fixed in tree and live, neither pinned by a test

- **Timeline.** 06:55:27 the proxy's first failed start (the earlier report). 08:36:42 the mint restarted on the loaded unit, with the owner at the keyboard (the 08-41 report: the owner pasted the failing `systemctl restart ai-meter.service`), which minted `paperless-ai` and brought the proxy up. 08:38:35 `056a1c7a1` in tree (`restartTriggers` on the mint's script, `pkgs.diffutils` in its `runtimeInputs`), 08:40 `8302e7832` (the runbook trap). Six switches since, the mint before the proxy each time (a)).
- **The mechanism the earlier report left "not established"** was traced by the 10-19 report (its item 3): the switch of 06:53:42 stopped and restarted `ai-meter-keys` while the unit on disk still named generation 1101's script (no `paperless-ai` client), then modified the rendered `ai-meter-config` to name the client.
- **Not established by this run:** which generation first carried the fix (the live unit file of generation 1109 carries it; the first mint run after the commit, 09:34:43 on 2026-12-31, is the earliest candidate); and whether the mint's six runs since owe to `X-Restart-Triggers` or to the unit file's own change, which changed with it.
- **Residual:** no test pins either fix (b) #1 and #2).

### 2. This done-prompt task: nine claims for one window, one report, no verdict for 37 hours

Journal facts 43815 to 44345. Enqueued 2026-12-31 01:41:41. Claims at 01:42:17, 07:42:33, 10:58:02, 16:59:59, 2027-01-01 02:40:17, 08:40:13, 08:40:55, 14:41:26 and 14:41:33 (this run).

- The claim of 07:42:33 wrote the earlier report (skeleton 07:46, filled by 08:40, with its docs-health edits) and was `released [effect=unknown]` at 10:58:02, 3 h 16 min after its claim; the line names no cause. No verdict was recorded, so the queue re-claimed the task.
- After it, six claims produced nothing: four ended in `rate limited (retry after 6h0m0s)` 20 to 80 s after the claim (`agent run failed: exit status 1`), two in the pool's own rate-limit gate (`retry after 39s`, `retry after 6s`). Before the report, the claim of 01:42:17 ended the same way.
- The existing rows own the class: `TODO_LIST.md:1734` (write `$TQ_RESULT_FILE` right after the report commit), `:3879` (verdict-loss ordering; verdict-complete on a footer-bearing report commit), `:2036` (the lease), `:2026` (the 0-byte verdict file). No new row.

### 3. The queue side of the window itself (by citation, unchanged)

The earlier report's d) #3 stands: four rate-limit requeues and two releases with `[effect=unknown]` among the window's own tasks (A, B, C, D, E; re-read in the dump of this run: the five `task.completed` facts are 42230, 42605, 42938, 43040 and 43812, the last at 2026-12-31 01:38:10).

### 4. Documentation debt found by this pass (repaired in its docs-health log)

- The earlier report leads with "Live failure found while writing (read first)": an outage that ended 56 minutes after that report was committed. Every later reader was sent to a dead service.
- `CHANGELOG.md:25` ends at "live, broken, since the switch of 2026-12-31 06:53"; `FEATURES.md:91` ends at "took Paperless down"; no CHANGELOG entry existed for the mint's two fixes; `AGENTS.md` carries the lesson of the oneshot mint nowhere (the 08-41 report's f) #27 asked for it).

## e) WHAT WE SHOULD IMPROVE

1. **The double dispatch (recorded as the prompt asks).** One window, nine claims of one task. The dispatch-time dedup of this prompt worked (one grep found the same-window report), but it ran six claims too late. The repair is at the pool, and it is already queued: verdict-complete on a footer-bearing report commit (`TODO_LIST.md:3879`) and the verdict file right after the report commit (`:1734`). This run writes its verdict file in the same command as its commit.
2. **A report that opens with a live failure gets a dated addendum when the failure ends.** The session that ended the outage wrote its own report and left the first one's banner standing. The rule is the mirror of "a 'not deployed' claim ages with the session": a live-failure claim ages too, and the report that made it is where the next reader looks. Done here for this one; a practice, not a row.
3. **A fix made by hand gets its pins the same day.** Two defects were fixed in an hour on 2026-12-31 and carry no test 30 hours later (b) #1 and #2); the rows are `[ready]` and nothing has taken them.
4. **The pool's rate-limit re-claims are paid first requests.** Four claims died on the same `rate limited (retry after 6h)` within 80 s; each cost a run for nothing. Rows `TODO_LIST.md:1735`, `:2026` and `:3879` own the class; named here as this window's measured cost.
5. **An empty answer is a failed read, again.** This run's first `busctl` probe built the unit paths without the suffix escape (`ai_2dmeter.service`) and eight units answered `Invalid object path`; the right path is `ai_2dmeter_2eservice`. AGENTS.md's rule ("`_XX`-escape every non-alphanumeric of the raw unit name") already covers it; nothing to change.

## f) UP TO 50 NEXT THINGS

Ordered by value. "Row" means the row exists in `TODO_LIST.md`; "queued" means appended by this run.

1. Pin the two mint fixes: the unit-text pins in `tests/test-ai-meter.nix`, the VM leg that adds a client between two generations, a missing tool that fails the persistent branch, a selftest of that branch — rows `TODO_LIST.md:4299` and `:4300` (b) #1 and #2).
2. The `restartTriggers` audit of every `RemainAfterExit` oneshot whose output a `Requires=` + `After=` unit reads — **queued** (the 08-41 report's f) #8 names four candidates).
3. A post-deploy leg: every key file the rendered ai-meter configuration names exists and the proxy's `/health` answers ok — **queued** (the 08-41 report's f) #17 and #18).
4. The two deploy-gate legs (refuse a `-dirty` revision; a kept failed unit is a FAIL) — row `TODO_LIST.md:4301`.
5. Format, lint and walk the three Nix files of task E — row `TODO_LIST.md:4302`.
6. The `paperlesswf` negative legs — row `TODO_LIST.md:4303`.
7. The two library twins — row `TODO_LIST.md:4304`.
8. `scripts/tq-commit.sh` — row `TODO_LIST.md:1312`.
9. The DOMAIN_LANGUAGE entry for `llmUpstream`, "AI suggestions" and gate A4 — the earlier report's f) #9, still not written.
10. The live Gatus configuration read once for the wedge check (neither pass read it).
11. By citation of the earlier report's f) #10 to #14: the CI deploy key, the Observable imports push, the polkit owner part, the relay question, E item 4, the queue's intake.

## g) UP TO 3 QUESTIONS

1. **Gate A4** (row `TODO_LIST.md:4306`, unchanged): once the stage-0 eval of the suggestion quality is green against llama-chat, is "AI suggestions" switched on as declared, or is the correspondent created too?
2. **The Caddy TLS wedge** (row `TODO_LIST.md:4307`, unchanged): file the issue upstream from the draft of 2026-12-23, or keep it as runbook section and Gatus check only?
3. **The outage question of the earlier report (row `TODO_LIST.md:4305`) is closed by events, not re-asked:** recovered forward at 08:36:42 on 2026-12-31 with the owner at the keyboard; the host never returned to generation 1101 and runs 1109 today. Ticked with that evidence.

## h) BAND DRIFT

**None recorded.** Read fresh in this run at 14:44: `TQ_DB=/mnt/pool/services/tq/tq.db tq facts --after 0 --type task.reprioritized` answers `(0 facts)`; the control `--type task.dead-lettered` answers `(630 facts)`, so the query ran. The type column of the dump holds twelve types and no reprioritized one (claimed 18,545; requeued 14,843; error.observed 3,658; enqueued 2,292; failed 2,152; completed 1,334; dead-lettered 630; cancelled 353; incident.task-minted 278; released 212; question-asked 48; cancel-requested 1). Five lines of the dump contain the word inside the TEXT of requeued facts (earlier done prompts quoting their own search); none is a fact of that type. No priority of the window moved in the journal's record.

## Docs-health log (what this pass wrote, and why)

- **This report**, filled in place over the skeleton `3e02a1793`, as its own commit and not an amend: the report, its index entry and the message of the skeleton name that commit, and an amend would orphan the hash they cite.
- **The earlier report:** a dated addendum at its end (the outage over, the mechanism traced, the fixes live, its first rows ticked). Its body is not rewritten.
- **`docs/status/README.md`:** the index entry of this report, completed with the outcome.
- **`CHANGELOG.md`:** one entry at the top for the mint's two fixes and the end of the outage (no entry existed); the entry of the workflow (line 25) carries a dated update sentence instead of "live, broken" standing alone.
- **`FEATURES.md:91`:** the Paperless row's AI sentence completed with the recovery and the live fixes; the file was formatted through dprint on a copy first and the copy adopted only after its word multiset, backtick count and fence lines matched the hand-edited file (the table realigns).
- **`CHANGELOG.md` is not dprint-canonical and was not formatted:** a stdin format run keeps every word of the file and drops four backticks (21,292 against 21,288), the nested-span class of the whole-tree run of 2026-12-31; the file stays out of format runs until those spans are found (the tree's format check does not claim it: `dprint check` answers rc 14 for it, 2026-12-22).
- **`AGENTS.md`:** one bullet under Session Discipline (the oneshot mint and its reader: the three reads and the two fixes of 2026-12-31).
- **`TODO_LIST.md`:** two ticks with evidence (`:4298` recovered, read live; `:4305` closed by events) and two rows appended (f) #2 and #3); no row reworded or deleted. Rows 4299 to 4304, 4306 and 4307 stay open.
- **Not archived:** no report moved to `docs/status/archived/`. The earlier report keeps six open follow-up rows, and the three closeouts of the window are not taken by the archive convention (the earlier report's docs-health log). A move is also a rename, which puts the commit through the hook's whole-flake walk on a box at IO pressure `some` 29 percent.
- **Not edited, on purpose:** `docs/todo/*.md` and `docs/DOMAIN_LANGUAGE.md` (outside the done prompt's scope list; both owed writes are named above), `ROADMAP.md` (nothing of this window is a long-term idea), `README.md` (its Gatus stamp was not re-read: no check of this pass moves the count).

## Self-review

- **Claims and their evidence.** Every file:line of a) and b) was read at `3e02a1793`; every LIVE line was read on the host between 14:43 and 14:50 (bus properties, `ss`, journals with full dates, the unit files under `/etc/systemd/system`, `/health` over a bash `/dev/tcp` socket); the journal figures come from one dump (44,346 facts) and one direct query with its control.
- **Not verified by this run:** the VM tests and negative legs of the window (none rebuilt; this commit is documentation); `checks.x86_64-linux.statix`, `.deadnix` and the flake walk at HEAD (row `TODO_LIST.md:4302` stands); the live Gatus configuration (the wedge check, the Turso line, the canary and Pocket ID mail checks: the path of the configuration file was not found from the unit's properties in this run, and the directory `/run/gatus` holds `oidc.env` only); the key files under `/run/ai-meter-keys/` (the directory is not readable for this user); the Paperless page over its vHost (the units are active and the provisioner finished; no page was requested); the polkit collector values; whether rows 4299 to 4304 were dispatched since they were queued.
- **A claim this report makes that a reviewer should check first:** that row `TODO_LIST.md:4305` may be ticked. It rests on the 08-41 report's wording ("the user pasted an SSH shell") and on the host never having returned to generation 1101 (the profile is 1109 at HEAD today); the owner was not asked in this run, and the row's second half (whether the 07:57 deploy should have been forced through the storm) is closed as moot, not answered.
- **What this run would do differently:** build the bus paths right the first time (e) #5), and locate the live Gatus configuration before claiming a re-read of its lines.

_Attribution:_ written by the status reporter of the done prompt (task `000001a2c98ba4554b7befc489b700000000`), one session, 2027-01-01 14:41 to about 15:15 CET.

---

**Addendum 2027-01-01 16:10 CET (the done prompt's third pass, task `000001a2c98ba4554b7befc489b700000000`; [its report](./2027-01-01_15-48_re-verification-third-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md)).** Two lines of this report aged within the hour. (1) The host no longer runs generation 1109: another session's deploy of 15:38 switched generation 1110 at 15:50 (revision `efe993436…-dirty`) and the order this report observed six times held a seventh time (the mint `Finished` at 15:51:07.4625, the proxy `Starting` at 15:51:07.4690); ai-meter answers `/health` and the Paperless units are active. (2) The claim that wrote this report did not complete: the journal holds its release at 15:42:10 (fact 44365, `{"effect":"unknown","reason":"lease-expiry"}`) and the re-claim in the same millisecond, although e) #1 above says the verdict file was written with the commit; the file of that minute, `/tmp/tq-verdict-1440850198.json`, is 0 bytes (which claim owned it is read from its time alone). The third pass wrote its verdict file before its first long step.
