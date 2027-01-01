# Five-task window of 2026-12-23 to 2026-12-30, done prompt: the whole-TLD gate, the Caddy wedge, error-page headers, the drive-ingest fixture, the mail canary, the Turso known-red, the Miniflux gate proof and the paperless AI workflow in tree — full status a to h and self-review

**Created:** 2026-12-31_07-46 CET (skeleton), filled in place 08:05 to 08:40 CET · the status reporter of the queue's done prompt (task `000001a2c98ba4554b7befc489b700000000`) · written on `c1f2b84f6` (HEAD from 07:46 to 08:03; the only commits between the start of the run and the fill were the daemon's `e2c7c68a2` and `f65b68426`, both `flake.lock` updates of other sessions; the filled report is committed on top of `f65b68426`, the skeleton stays as committed).

**Name note.** The file name carries the stamp of its skeleton (`07-46`) and the last working day of the window (`20261230`). The last completion of the window is 2026-12-31 01:38:10 (task E, its re-dispatch); the window's task ids span 2026-12-23 to 2026-12-31. The name is kept as committed: a rename is a move of a tracked file and would put the commit through the hook's flake walk.

> **Read this first on a resume.** This file was committed as a skeleton of eight placeholders at 2026-12-31_07-46. It is filled: no placeholder line remains. A reader who finds a section that still says it is a placeholder is looking at the skeleton commit (`c1f2b84f6`), not at this text.

**Live failure found while writing (read first):** Paperless and the AI meter are DOWN on evo-x2 since the switch of 2026-12-31 06:53 — `ai-meter.service` fails from 06:55:27 on a missing client key (`/run/ai-meter-keys/config/paperless-ai`), and the four Paperless units follow it. Section d) has the timeline, the recovery and what is not established. Nothing was fixed by this run (documentation-only scope).

The window: `000001a29f8a2b961ed4761ef55f00000000` (A, the services batch of 2026-12-23), `000001a2a64848a045e318de7bb300000000` (B, the services batch of 2026-12-26), `000001a2b32d9ac14ba6e3690f4800000000` (C, the drive-ingest fixture and its batch, 2026-12-27/28), `000001a2bb28f9d52474d3e77a1900000000` (D, the Miniflux gate-proof block and three paperless rows, 2026-12-28), `000001a2c713e5f37a501cdfc93400000000` (E, the paperless Apply-AI workflow and four more rows, 2026-12-30/31).

**Provenance.** A first full pass, not a re-verification: no earlier report under `docs/status/` (outside `docs/status/tasks/`) names the five task ids (grep at dispatch). Sources: the three closeouts the prompt names — [A](./tasks/2026-12-24_04-59_task-000001a29f8a2b961ed4761ef55f00000000.md), [C](./tasks/2026-12-28_06-17_task-000001a2b32d9ac14ba6e3690f4800000000.md), [E](./tasks/2026-12-30_19-35_task-000001a2c713e5f37a501cdfc93400000000.md) — read first and cited, not re-derived; B and D have no closeout and are read from their footer commits (`git log` by the Task-Queue-ID trailer); the queue journal (`tq facts`, 43,966 facts, dumped once to `~/.cache/tq-closeout-2026-12-31/facts.txt`); the tree at HEAD (`git grep`, `sed -n` on the cited lines); the live host (journal, bus, port probes, the deployed files under `/run/current-system` and the store).

## a) FULLY DONE

Verified at HEAD `c1f2b84f6` and, where a line says LIVE, on the host at 2026-12-31 07:5x to 08:0x.

### Task A — the services batch of 2026-12-23 (`…f8a2b961…`)

Journal: claimed 12-23 19:16; requeued 20:48 (rate limited, retry in 6 h); failed 12-24 05:19:06 (closeout cancelled, context deadline); completed 05:19:11 (the zero-cost re-dispatch). Footer commits: `07a82bef5` (the gate), `54c1acfe5` (phone records export, trailing-newline secret fix, the wedge check), `15abec53a` (the wedge named and made visible), `2b97e1338` (the nil dereference stated).

| Item                                    | Where it is at HEAD                                                                                                                                                                                                                                                                                                                     | Proof                                                                                                                                                                                                                                                                                                                                                                      |
| --------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1. Whole-TLD gate                       | `modules/nixos/services/dns-blocker.nix:844` (`singleLabelKeys`), called in the `processedBlocklist` builder (about line 289); `scripts/lib/dns-blocker-single-label-gate.sh`; `flake/parts/checks/dnsblockd-guards.nix:179` (`checks.dnsblockd-single-label-gate`); `scripts/negative-test-lints.sh:2531-2546` (`dnssinglelabel` legs) | LIVE: the deriver of the live mapping (`/nix/store/38pjvx8h194rlmnqfsgbfjvsndyxghp2-dns-blocker-processed/mapping.json`) carries the gate in its builder; the live dot-less keys are exactly the allowlisted four (`broadcasthost`, `local`, `sex`, `xxx`)                                                                                                                 |
| 2. TLS wedge of 2026-12-15              | `modules/nixos/services/gatus-config.nix:592` ("Caddy TLS Handshake (the wedge)"); the draft issue `docs/drafts/2026-12-23_caddy-tls-wedge-after-rejected-load-issue.md`; the lesson and the runbook section (AGENTS.md, `docs/services/caddy.md` "The TLS wedge after a rejected load")                                                | LIVE: the running Caddyfile (`/run/current-system/etc/caddy/caddy_config`) carries `admin off` twice, so the trigger (an in-process load) is closed on this edge. Not re-read in this pass: the wedge check in the live Gatus configuration                                                                                                                                |
| 5. Error pages carry the edge's headers | `modules/nixos/services/caddy.nix:329` (`securityHeaderLines`), `:353` (`errorRouteHeaders`), `admin off` asserted at `:914`                                                                                                                                                                                                            | LIVE: the 404 of `knowledge.home.lan` (`openssl s_client -connect 192.168.1.150:443 -servername knowledge.home.lan`) carries `X-Frame-Options: SAMEORIGIN`, HSTS, `X-Content-Type-Options`, `Referrer-Policy` and `Permissions-Policy`, and no `server:` header; the catch-all 404 the same. The live Caddyfile counts 250 `X-Frame-Options` and 120 `handle_errors` lines |

Items 3 and 4 of the closeout are blocked on the owner and sit in the queue as such (`TODO_LIST.md:508` `[blocked:user]`, the CI deploy key; `:510` `[blocked:push]`, the Observable imports push). They are b), not a).

### Task B — the services batch of 2026-12-26 (`…2a64848a…`), no closeout

Journal: claimed 12-26 13:17; released 14:40 (`[effect=unknown]`); failed 17:10; completed 17:22:42. Read from the footer commits: `3813379d0` (the polkit probe recorded live, the owner's part kept open), `73b5ee5bf` (hermes memory cap and CPU quota kept on measured peaks), `ded664303` (a bounce's rejected NDR counted apart from the bounce), `eeb045243` (the weekly canary with a staleness gauge and a check), `1d920c816` (Pocket ID mail send failures counted and paged), `1840d28ca` (the canary's first read queued).

- **Landed at HEAD:** `scripts/mail-relay-canary.sh`, `scripts/mail-relay-canary-metrics.sh`, `scripts/test-mail-relay-canary.sh`, `scripts/pocket-id-mail-failures-collector.sh` and its test, `scripts/test-mail-relay-verdicts-collector.sh`, `modules/nixos/services/pocket-id-mail-failures.nix`, the relay and Gatus modules; the selftests at `flake/parts/checks/selftests.nix:1135,1148`.
- **LIVE:** the Gatus configuration holds "Mail Relay Canary" and "Pocket ID Mail"; the collector's file reads `mail_relay_canary_last_run_epoch 1.798413459e+09`, `last_accepted_epoch 0`, `stale 1`; `polkit_agent_slot_owned 0`, `session_active 1`, `probe_errors 0` (no graphical session was logged in at the reading: `loginctl list-sessions` listed `pts` sessions only, so `0` is the honest reading of an unowned slot, not a fault).
- **The canary's first verdict is a bounce** (`e3e165e83`, the first read of 12-28): the relay takes the submission and Resend refuses it. That is the finding the canary was built for, and whether outbound mail is meant to work today is the owner's question already in the queue (`TODO_LIST.md:846`, `[blocked:user]`).

### Task C — the drive-ingest fixture and its batch (`…2b32d9ac…`)

Journal: claimed 12-27 22:31; requeued 22:32 (rate limited); claimed 12-28 05:02; released 06:34 (`[effect=unknown]`); completed 06:34:03. Footer commits: `2bc222fb8` (fixture hardened, negative legs), `e3e165e83` (canary verdict), `0416b7f18` (Turso mirror check truthful and known-red), `8d66591fe` (InboxClean gmail tag demote root cause), `f9e088141` (the hook lesson in AGENTS.md); the code itself rode the daemon carrier `abe47f584`.

- **Landed at HEAD:** legs 7d and 7e in `scripts/test-drive-paperless.sh:362-385`; the `driveingest` group of `scripts/negative-test-lints.sh:2549-2584` (a control and six mutations); `flake/parts/checks/fixtures-drive-ingest.nix:186-190`.
- **LIVE:** the Gatus configuration (line 2079 of the live file) carries `DiscordSync Turso Cloud Mirror Syncing (KNOWN-RED: …)` with the tag `known-red`. This answers the library's `[blocked:deploy]` entry "the Turso mirror check's first live read" (see the docs-health log; the library was not edited by this run).

### Task D — the Miniflux gate-proof block and three paperless rows (`…2bb28f9d…`), no closeout

Journal: enqueued 12-28 06:39:14; requeued 08:01 (rate limited); completed 14:00:54. Footer commits: `32c22c591` (the gate-proof block), `a2e239ef5` (paperless VM-test row: relay email settings), `206094f93` (paperless VM-test row: db backup wiring), `353ce49e6` (the green mail-wiring smoke noted).

- **Landed at HEAD:** `docs/services/miniflux.md` carries the gate-proof block (11 hits of its strings); `tests/test-miniflux.nix:188-190` runs the two negative hosts (`ssoonly`, `nooidc`); `docs/services/paperless.md:73` carries the row `Post-deploy smoke "mail wiring"`.

### Task E — the paperless Apply-AI workflow and four more rows (`…2c713e5f…`)

Journal: claimed 12-30 14:11; failed 16:41; claimed 17:11; requeued 19:38 (rate limited, "agent closeout failed"); completed 2026-12-31 01:38:10. Footer commits: `3ac52085a` (paperless-gpt custom fields stay blocked on the field menu), `57ef30d74` (the app_config precedence probe stays blocked on root), `fb5093858` (the Apply-AI row closed), `3207aff81` (the project-discovery-daemon IO taming row closed), `a1924f8cb` (the PMA `Environment=` splitting row stays open). The code rode eight daemon commits (`690c7cdc2`, `32b30aee7`, `0bb99ff81`, `8cebefe35`, `b03ac87f5`, `f399a8fad`, `776071cae`, `c2ad12397`).

- **Landed at HEAD:** `modules/nixos/services/paperless.nix:290` (`llmUpstream`), `:570` (`workflows`), the assertions `:726-737`, the provisioner's done line `:1619` (`ensured_workflows`); `tests/test-paperless.nix:417` (step 12b); the runbook `docs/services/paperless.md:265`; `platforms/nixos/system/configuration.nix:1137` (`paperless-ai = { user = "paperless"; envKey = "PAPERLESS_AI_LLM_API_KEY"; }`).
- **NOT live as intended:** the first switch that carried it is the outage of d). The workflow is declared disabled behind gate A4, as the closeout says, and the provisioner's `ensured_workflows` line has never been read live: `paperless-dashboard-provision.service` has not finished a run since the switch.

## b) PARTIALLY DONE

1. **E item 1, the native "Apply AI suggestions" workflow.** In tree and proven by its VM test; its first live switch took Paperless down (d) #1). The live read the closeout names as its first follow-up (`ensured_workflows`, the disabled workflow in `/api/workflows/`, the two EnvironmentFiles of the four units) is owed.
2. **E's three Nix files carry no hook verdict.** The bytes landed in daemon commits (`--no-verify`) and the footer commits were docs-only, so no formatter leg, no `nix-import-lint`, no statix or deadnix run and no full `nix flake check --no-build` walk ran over them (the closeout's d) #3 says so; it stands at HEAD: the done prompt's own walk was not run either, see "Not verified").
3. **A items 3 and 4** are blocked (`TODO_LIST.md:508`, `:510`): the CI deploy key is the owner's, the Observable imports push waits on a push.
4. **B, the polkit verification.** The probe, the collector and the Gatus check are live; the owner's part (one real prompt after a graphical login) is `[blocked:user]` at `TODO_LIST.md:635` and `docs/todo/desktop.md:70`.
5. **C, the Turso row.** The check is live and known-red; the library's live-read entry is answered by this pass but not ticked (the libraries are outside the done prompt's scope).
6. **E item 4** (the `projects-management-automation` `Environment=` splitting) was left for last and lost (the closeout's c) and d) #5); the row stays open (`a1924f8cb`).

## c) NOT STARTED

- Filing the Caddy TLS-wedge issue upstream: the draft exists (`docs/drafts/2026-12-23_caddy-tls-wedge-after-rejected-load-issue.md`), nothing shows it filed; whether to file is question 3 of g).
- Deciding the Caddy watchdog (the A closeout's item 4: should evo-x2 restart `caddy.service` by itself when a handshake hangs while port 80 answers) — a `[decision]` library row; no move in this window.
- Reading Caddy's `main` for the order of `SetOptions`, the loaders and the automation state (the A closeout's own third not-started line).
- E: the negative legs for the `workflows` and `llmUpstream` assertions (a `paperlesswf` group), the format and lint pass of the three Nix files, the live suggestion round behind gate A4, and a CHANGELOG and DOMAIN_LANGUAGE entry for `llmUpstream` and "AI suggestions" (the CHANGELOG entry is added by this pass; the DOMAIN_LANGUAGE entry is not: `docs/DOMAIN_LANGUAGE.md` is outside the scope list).
- B: the canary is built, its first verdict is a bounce, and nothing in this window fixed the relay.

## d) TOTALLY FUCKED UP

### 1. LIVE: Paperless and the AI meter are down since the switch of 2026-12-31 06:53 (the first live switch of task E's change)

Timeline, each line from a journal or a file read by this run (CET, 2026-12-31):

- **06:46** — another session starts `nix run .#deploy` (log `/var/log/systemnix-deploys/2026-12-31_06-46-17.log`). The tree it built was dirty: the running system's `configurationRevision` read `e081a2a7e67268445f39326411245296827da9a0-dirty` afterwards.
- **06:53:43** — `/run/current-system` flips to `/nix/store/32pjgfajnm50gypihxlqggfxrs0i4dml-…`; the profile stays on `system-1101-link` (revision `434a65009`).
- **06:53:45 to 06:54:00** — the switch stops `ai-meter.service` (after 15 h 40 min of service) and `ai-meter-keys.service`.
- **06:54:40** — `ai-meter-keys.service` starts once and finishes in the same second. The script it ran is generation 1101's: its own error line names the path (`/nix/store/4qzxzyz13rpic9i6f7mgw97m608znk6a-ai-meter-keys-mint/bin/ai-meter-keys-mint: line 39: cmp: command not found`), while the unit on disk names `q9abicr24iiapgw1v4xsbp9c3awcckgj-ai-meter-keys-mint` (read 08:04 from `/etc/systemd/system/ai-meter-keys.service` and from the loaded unit's `ExecStart`). Generation 1101's client list has no `paperless-ai`, so `/run/ai-meter-keys/config/paperless-ai` was not written.
- **06:54:41** — `ai-meter.service` starts and listens (on the still-old rendered configuration).
- **06:54:42** — the sops step logs `modifying rendered secret: ai-meter-config`: the rendered configuration now names the client `paperless-ai`.
- **06:54:47** — `paperless-task-queue.service` fails: `Failed to load environment files: No such file or directory` (`EnvironmentFile=/run/ai-meter-keys/paperless-ai.env`, result `resources`); `paperless-web` and `paperless-consumer` follow it (`Dependency failed`).
- **06:55:02 to 06:55:27** — `ai-meter.service` is stopped and started again on the new configuration and exits at once: `config /run/secrets/rendered/ai-meter-config is not valid: client paperless-ai: read key file: open /run/ai-meter-keys/config/paperless-ai: no such file or directory`. It never starts again: `start-limit-hit`.
- **06:57, 07:43, 07:51** — three deploys are refused with exit 13 (the lock of the first); the first deploy's log writer dies and the run is recorded `deploy UNFINISHED code=70 … after 4231s` at 07:56:48; its activation process was still alive at 07:58, held by `paperless-dashboard-provision.service` (`busctl … ListJobs` named that one job).
- **07:57:19** — another session starts a deploy with `DEPLOY_FORCE_PRESSURE=2`: past an I/O storm (PSI some 71.41 %, a disk 101.2 % busy) and "into a trip-recent window against the freeze-#40 evidence" (the log's own words). Its battery prints `⚠ 12 failed unit(s) — review before deploying`, lists `ai-meter`, `paperless-scheduler`, `paperless-task-queue`, `paperless-triage` and `paperless-facts-sync` as `failed`, and ends `160 passed, 4 warnings, 0 failed … safe to deploy`. It builds from `c1f2b84f6` — this run's own skeleton commit, documentation only, so the same system content as the dirty tree plus the lock update.
- **08:04 (the last read before this report was committed)** — `/run/current-system` names the new system (`nk1cn3dq8n54yvb40wx51mlh5q0bcjd3-…`, revision `c1f2b84f6…`), its activation still running (`switch-to-configuration test`). `ai-meter.service` `failed` (`start-limit-hit`, 149 failed starts since 06:55), `127.0.0.1:8107` refused; `paperless-task-queue` and `paperless-scheduler` `failed` (`start-limit-hit`), `paperless-web` and `paperless-consumer` `inactive`, `paperless-dashboard-provision` looping in its start (`activating`); `papdashboard` running again (it had exited 69 at 07:55). The printed restart and start lists of that deploy name neither `ai-meter-keys.service` nor `ai-meter.service`, so it was not expected to end the outage.
- **08:13 to 08:22 (the last read before the commit)** — the 07:57 deploy is recorded `deploy UNFINISHED code=70 … after 954s` at 08:13:13 (its log writer died a second time) with its activation process still alive; a third `nh os switch` (log `/var/log/systemnix-deploys/2026-12-31_08-14-00.log`) is in flight. The units read as at 08:04 (`ai-meter`, `paperless-task-queue`, `paperless-scheduler` `failed`; `paperless-web`, `paperless-consumer` `inactive`; the provisioner looping); the mint has not run since 06:54:40. Paperless is down for 1 h 28 min at this reading.

**What is established.** The rendered proxy configuration and the key mint of one generation disagreed on the client list for as long as the switch took, and the proxy's start was not ordered behind a mint of its own generation. Every Paperless unit that takes `paperless-ai.env` (task E's `envKey`) fails on the missing file; the proxy fails on the missing mirror.

**What is not established.** Which step of the switch started the mint with generation 1101's unit file (the mint was restarted before the new unit file was loaded, or the render of the new configuration restarted the proxy without re-running the mint); and why the mint was not run again with the new unit afterwards. The recovery does not depend on it.

**Recovery (root; not done by this run).** `systemctl restart ai-meter-keys.service` on the loaded unit, read its journal for `minted client key for paperless-ai`, then `systemctl restart ai-meter.service` and the four Paperless units (`paperless-task-queue`, `paperless-scheduler`, `paperless-web`, `paperless-consumer`); prove `127.0.0.1:8107` answering and the Paperless page. Rolling back to generation 1101 also ends it (that generation has no `paperless-ai` client) at the price of every other change of the day. Re-pin the running generation first: a deploy was in flight at 08:04 and a third one at 08:22.

**A second defect met on the way (not the cause).** `cmp` is not on the mint's PATH: `runtimeInputs = [ pkgs.coreutils ]` (`modules/nixos/services/ai-meter.nix:472`) and this nixpkgs' `coreutils-9.12` (`q6644a4ymkpgp11byxyl1l43l2rljz8b`) ships no `cmp` (its `bin` was listed at 08:07). The persistent-key branch prints the error on every run and re-installs both key files each time; it works by accident of `!`.

### 2. A tree check is red at HEAD: `doc-counts`

`nix build --no-link --print-out-paths .#checks.x86_64-linux.doc-counts` fails at `c1f2b84f6`: `README gatus endpoints asserts 385, eval truth is 386` (rc 1, 3.8 s). Three Gatus checks were added after the stamp of 03:19 (`6a5a74f67`) without one: "Paperless Facts page", "stargazer-log", "stargazer-log census". Which commit added the one that moved the count past the stamp is not named by this run. The stamp is repaired by this pass (docs-health log); the check is green again.

### 3. The queue side of the window

- Four rate-limit requeues (A 20:48, C 22:32, D 08:01, E 19:38 — the last with "agent closeout failed") and two releases with `[effect=unknown]` (B 14:40, C 06:34): six of the window's ten non-final events are the pool's own.
- E's first attempt committed nothing in 150 minutes and was cut by the context deadline (its closeout, d) #1); its deadman removed a lease that was not its own, and the daemon swept the module in three batches (d) #2); no pre-commit hook ran over the eval-relevant bytes (d) #3).
- `[blocked:user]` and `[blocked:deploy]` rows were dispatched as work: B was a `[blocked:user]` row and D had no tag at all in the prompt's listing. 162 `[blocked:user]` and 42 `[blocked:deploy]` rows sit among the 3633 open rows of the queue (cap 3555, WARN).
- Today's one dead letter (06:54:38, `…2c942645…`, "agent run failed: exit status 1: value=AGENTS.md") is not ai-meter's and not this window's; named in passing, not read.

### 4. Documentation debt found (reported, partly repaired by this pass)

- `FEATURES.md:91` still sold "Paperless AI on the NPU LLM (FastFlowLM …)" — FastFlowLM is off since 2026-11-05 (repaired below).
- No CHANGELOG entry existed for task E's change or task D's block (added below).
- `docs/todo/services.md:140` (hermes re-size) reads `- [ ]` with a "DONE 2026-12-26" text while its queue twin is `[x]` (`TODO_LIST.md:670`) — a split between the two surfaces (not edited: outside the scope list; queued).
- The three closeouts say "in tree, deploy pending" for A items 1 and 5 and E item 1; the first two are live now and the third went live broken (dated addenda appended below).

## e) WHAT WE SHOULD IMPROVE

1. **A changed client list must re-run the key mint before the proxy restarts.** Order `ai-meter.service` after `ai-meter-keys.service` (`Wants`/`Requires` plus `PartOf`), or let the proxy's `ExecStartPre` run the mint of its own generation; pin it with a VM leg that adds a client between two generations. (Queued.)
2. **The mint's PATH.** Name the package that ships `cmp` (`pkgs.diffutils`) in `runtimeInputs`, and make a missing tool a failed run: a script that "works" through `!` hides the defect (the 2026-12-18 lesson of the PATH of a unit). (Queued.)
3. **A proxy that refuses its configuration should page at once.** `ai-meter` sat in `start-limit-hit` for over an hour; the post-deploy battery of the 06:46 deploy never ran to its summary (log writer dead), and the 07:57 battery graded the same failed units as one WARN line. A unit that the to-be-deployed system keeps and that reads `failed` belongs in the FAIL column. (Queued.)
4. **Deploys from a dirty tree.** The 06:46 deploy switched a `-dirty` system; the rollback gate compares revisions and has nothing to say about `-dirty`. Refuse unless named. (Queued.)
5. **`DEPLOY_FORCE_PRESSURE=2` was used twice in one hour** (06:46 and 07:57) against the gate's own printed evidence; the second time with five units of one service failed. A force past the pressure gate should print the failed units beside the pressure numbers, so the two reads travel together.
6. **Re-stamp on the Gatus edit.** Every new Gatus check moves the README count; the author of the check owes the stamp (three checks landed without it; `doc-counts` was red for every session's commit until this pass).
7. **Queue and library must not drift.** The hermes row split on 2026-12-26 and stayed split for five days; a `[x]` tick of the queue without the library twin passes the gate as a WARN only.
8. **The daemon carries eval-relevant bytes with `--no-verify`** (E's d) #3, unchanged): the formatter, `nix-import-lint` and statix never saw three Nix files. `scripts/tq-commit.sh` (row `TODO_LIST.md:1307`) is the known way out; its priority rose with this window.
9. **Blocked rows reach the pool.** B was `[blocked:user]`, D untagged; a dispatcher-side filter (or the tag on D's row at mint time) would have saved two paid dispatches.
10. **The closeout's clock.** E's closeout began at 19:35 of a clock ending 19:41 and harvested nothing (its own words); this done prompt is where its six follow-ups had to land. A closeout that cannot harvest should write "not harvested, N candidates" (it did) and the done prompt must read it (this one did).

## f) UP TO 50 NEXT THINGS

Ordered by value. "Queued" means appended to `TODO_LIST.md` by this run (the list is in the docs-health log); "row" means a row already existed.

1. Recover Paperless and ai-meter (restart the mint of the loaded unit, then the proxy and the four Paperless units; prove 8107 and the page; then read `ensured_workflows`) — **queued**, the first row.
2. Order the proxy behind the mint of its own generation, with a VM leg — **queued**.
3. `cmp` into the mint's `runtimeInputs`, with a selftest of the persistent branch — **queued**.
4. Two deploy-gate legs: refuse a `-dirty` revision; battery section 6 FAILs on a kept failed unit — **queued**.
5. Format, lint and walk the three Nix files of task E as the hook would have — **queued**.
6. Negative legs for the `workflows` and `llmUpstream` assertions (`paperlesswf`) — **queued**.
7. Tick the two library twins this window left open (hermes at `docs/todo/services.md:140`; the Turso live-read entry) — **queued**.
8. `scripts/tq-commit.sh` with a selftest — row `TODO_LIST.md:1307`; the lesson of two windows.
9. A DOMAIN_LANGUAGE entry for `llmUpstream`, "AI suggestions" and gate A4 — not queued (a doc line; the owner's next docs pass), named here because the term is now user-facing.
10. A items 3 and 4: the CI deploy key (row `:508`), the Observable imports push (row `:510`).
11. B: the polkit owner part (row `:635`), the relay question (row `:846`).
12. E item 4, the `Environment=` splitting (row at `TODO_LIST.md:690`, left open by `a1924f8cb`).
13. The Caddy wedge: the live Gatus check read once (not re-read here) — a five-minute read, not queued.
14. The queue's intake: 162 `[blocked:user]` and 42 `[blocked:deploy]` rows among 3633 open against a cap of 3555 — the ratchet row of the queue header owns it.

## g) UP TO 3 QUESTIONS (each appended to the queue with `— BLOCKED:` unless a row exists)

1. **Paperless is down since 06:55.** Recover forward on the in-flight generation (restart the mint and the units) or roll back to generation 1101? And should the 07:57 deploy, forced through the storm with five units of one service failed, have been let through?
2. **Gate A4** (task E's question, re-asked): once the stage-0 eval of the suggestion quality is green against llama-chat, is "AI suggestions" switched on as declared (title overwritten, tags created, correspondent matched only), or is the correspondent created too?
3. **The Caddy TLS wedge:** file the issue upstream from the draft of 2026-12-23 (through verify-before-filing and github-voice), or keep it as runbook and check only?

Not re-asked: whether outbound mail is meant to work (row `TODO_LIST.md:846`, `[blocked:user]`).

## h) BAND DRIFT

**None recorded.** `TQ_DB=/mnt/pool/services/tq/tq.db tq facts --after 0 --type task.reprioritized` answers `(0 facts)`; the control `--type task.dead-lettered` answers `(630 facts)`, so the query ran. The journal's vocabulary holds no reprioritized type at all (its types: `task.claimed` 18456, `task.requeued` 14766, `error.observed` 3476, `task.enqueued` 2285, `task.failed` 2145, `task.completed` 1332, `task.dead-lettered` 630, `task.cancelled` 345, `incident.task-minted` 272, `task.released` 211, `task.question-asked` 47, `task.cancel-requested` 1). No priority of the window moved in the journal's record.

## Docs-health log (what this pass wrote, and why)

- **This report**, filled in place over the skeleton. Committed as its own commit: HEAD had moved from `c1f2b84f6` to `f65b68426` (the daemon's second `flake.lock` commit, 08:14) before the fill was committed, so the skeleton commit stays as it is and the amend was not made.
- **`README.md:86`**: the Gatus count re-stamped 385 to 386 with the reason (three checks landed unstamped; the one that crossed the stamp is not named). `checks.x86_64-linux.doc-counts` built green afterwards (the commit log of this run holds the line).
- **`CHANGELOG.md`**: two entries at the top — task E's workflow (in tree, disabled behind gate A4, its first live switch dated 2026-12-31 with the outage) and task D's block (Miniflux gate proof and its two negative hosts). The entries of A (lines 53 to 55), B (36, 38) and C (26, 33) were already there; their "live from the next deploy" clauses are now true and are annotated in the closeouts, not rewritten.
- **`FEATURES.md:91`**: the Paperless row names the native AI route (llama-chat through ai-meter, `llmUpstream`) and that FastFlowLM is off.
- **`TODO_LIST.md`**: 7 `[ ]` rows and 3 `— BLOCKED:` rows appended (10; above the session cap of 3 because a live failure is the exception the queue header names); no existing row was reworded or deleted; no `[x]` tick: every landing of the window was already ticked by its own task (hermes `:670`, the IO taming `:691`, the C and D rows `:677-684`, the drive rows `:608-609`, the AI workflow row).
- **Three dated addenda** at the end of the closeouts of A, C and E (their "deploy pending" lines, corrected by annotation).
- **`docs/status/README.md`**: the index row of this report.
- **Not archived:** no report was moved to `docs/status/archived/`. The candidates this pass read (the three closeouts under `docs/status/tasks/`, which the archive convention does not take, and no window report with all its items closed) did not qualify; A's items 3 and 4 and E's follow-ups are open.
- **Not edited, on purpose:** `docs/todo/*.md` (outside the done prompt's scope list; the two owed library writes are queued as f) #7), `docs/DOMAIN_LANGUAGE.md` (same), `ROADMAP.md` (nothing of this window is a long-term idea: every open item is a queue row).
- **Concurrent activity:** the daemon's `e2c7c68a2` (07:44) and `f65b68426` (08:14), both `flake.lock`, landed under this run; another session's three deploys (06:46, 07:57, 08:14) are in d). Neither is this run's.

## Self-review

- **Claims and their evidence.** Every file:line of a) was read at `c1f2b84f6`; every LIVE line was read on the host between 07:50 and 08:22 (journal, bus, `openssl s_client`, the deployed files); the journal figures come from one dump of `tq facts` (the dump is outside the tree, under `~/.cache/tq-closeout-2026-12-31/`).
- **Not verified by this run** (said so above, repeated here): the wedge check in the live Gatus configuration; the reproduction under `~/.local/state/caddy-tls-wedge-repro/`; the VM tests and the negative legs of the window (none was rebuilt for this pass: its commit is documentation); the live `ensured_workflows` line (the provisioner has not finished a run since the switch); which commit moved the Gatus count; the mechanism of the old mint script in d) #1.
- **A claim this report makes that a reviewer should check first:** that one restart of `ai-meter-keys.service` on the loaded unit writes the missing key. It rests on the loaded unit naming the new script and on the new script's client list (the script was read: `paperless-ai` is a runtime-mint client with `envKey`). The restart itself was not done and not observed.
- **What this run would do differently:** read the first failed start of every unit the switch created before the analysis (the 2026-12-22 lesson), which would have put the outage at the top of the run instead of an hour in.

_Attribution:_ written by the status reporter of the done prompt (task `000001a2c98ba4554b7befc489b700000000`), one session, 2026-12-31 07:2x to 08:4x CET.

---

**Addendum 2027-01-01 15:10 CET (the done prompt's re-verification pass, task `000001a2c98ba4554b7befc489b700000000`; [its report](./2027-01-01_14-45_re-verification-done-prompt-five-task-window-20261224-20261230-same-window-second-pass-landings-rechecked-at-head-outage-of-2026-12-31-over-ai-meter-and-paperless-live-again-a-to-h.md)).** The live failure of the banner above is over: ai-meter and the four Paperless units were recovered at 2026-12-31 08:36:42, 1 h 41 min after the first failed start, by a restart of the key mint on the loaded unit ([the 08-41 report](./2026-12-31_08-41_ai-meter-start-limit-paperless-ai-missing-key-mint-restart-trigger-cmp-path.md)). The two defects behind it are fixed in tree (`056a1c7a1`: `restartTriggers` on the mint's script, `pkgs.diffutils` on its PATH) and live on generation 1109, whose mint has run before the proxy at each of the six switches since. The mechanism d) #1 left "not established" was traced by [the 10-19 report](./2026-12-31_10-19_orphaned-switch-to-configuration-freed-calm-gate-non-boot-wait-fixed-gen-1104-live-ai-meter-page-empty-diagnosed-as-io-storm-dashboard-retry-loop-full-status-a-to-h-and-self-review.md) (its item 3): the switch restarted the mint while the unit on disk still named generation 1101's script. The rows this report queued first are ticked or narrowed (its `TODO_LIST.md` rows 4298 and 4305 ticked; 4299 and 4300 keep their test pins open); the re-verification report's a) to d) carry the reads.
