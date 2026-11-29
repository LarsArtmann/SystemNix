# 2026-11-29 21:58 — dnsblockd `FULL` tracking rung: in tree, NOT LIVE, every deploy blocked upstream — full status and self-review

**Session type:** owner request "I want dnsblockd in full tracking enabled mode!" (pasted from the client page: "Domains are not recorded in this tracking mode … Per-domain history needs METADATA_AND_DNS or a higher mode"), then this status request. One session, 16:32 → 21:58 CET. No deploy fired, no commit by hand, no push, no edit in the upstream repo. Clock: `date` → `2026-11-29 21:58`.
**HEAD at report time:** `2e07a9fc4` (auto-commit daemon, 21:59:05).

## Scope line

**Verified in this session (command → result):**

- Live posture, read at 21:59:41: `/run/current-system` = `q0g8bhvc…-nixos-system-evo-x2-26.11.20261124.58d0d3e`, profile `system-1035-link`, boot `854ac6dc` (unchanged since 16:32), dnsblockd PID 4867 = `dnsblockd-f1cac32` with config `z2p7966f…`, and `rg -o '"tracking_mode":"[A-Z_]+"'` on that file → `"tracking_mode":"METADATA_ONLY"`. Nothing from this session is live.
- Rendered config, exact text: `nix derivation show /nix/store/y2jj810d…-dnsblockd-config.yaml.drv | jq '.derivations[] | .structuredAttrs.text'` → `tracking_mode FULL`, `journal_enabled True`, 57 keys; against the live config the only differing keys are `tracking_mode` (this change) and `blocklist_mapping_file` (blocklist store path drift from the 15:00 lock wave, not this change).
- Test legs, standalone and exactly as committed: `nix build -L` of the eight tracking-rung legs sliced out of `tests/test-dns-blocker-render.nix` → builder printed `tracking-rung isolated: all 8 eval legs OK` on the shared tree at `63e9b4e6` (no neutralisation; `~/.cache/dnsblockd-tracking-mode/final-shared-asis.summary`).
- Negative proof: four mutations (literal re-hardcoded, `NO_TRACK` added to the enum, rung warning removed, host lowered to `METADATA_AND_DNS`) → `4 of 8 leg(s) failed`, exactly the four matching legs, files restored byte-identical (`final-mutation.run.log`, `mutation.clean.log`).
- Full host eval with the change: `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` in a frozen worktree at `f6437ce9` → rc 0 in 1m42s, `h9134jix…-nixos-system-evo-x2-27.05.20261127.78cc855.drv` (`toplevel-frozen.log`). The same eval in the shared tree died rc 102 after 9m54s (`contents have changed`, parallel-session churn; `toplevel-shared.log`).
- Build plan: `nix build …toplevel --dry-run` at `f6437ce9` → 2322 derivations to build, 1517 paths to fetch (4.0 GiB), including `8zw2cfdq…-dnsblockd-1bdb26e.drv` (`toplevel-dryrun.log`).
- dnsblockd build: `nix build` of that derivation in this session → compile error `query_log_page_templ.go:15:2: templ redeclared in this block` / `:9:8: other declaration of templ` (`nix log` of the drv). Root cause reproduced by running the build's own generator (`hdyaqbyaa…-templ-0.3.1100/bin/templ generate -f …/query_log_page.templ`) in a throwaway worktree of the upstream repo: + `import "github.com/a-h/templ"`, + `import templruntime …`, − `templruntime` from the block, while the template's own import block (`.templ` line 6) keeps `"github.com/a-h/templ"`.
- The failing derivation's output `b29fh4an…-dnsblockd-1bdb26e` is the dnsblockd `ExecStart` binary of the toplevel (deploy log `2026-11-29_18-23-32`, line 252).
- Live storage, read-only (`sqlite3 'file:/var/lib/dnsblockd/tracking.db?mode=ro'`): newest 200,000 rows (01:31:01 → 16:52:18), all at persisted rung `2` = `METADATA_ONLY`: 130,669 DNS rows all with a domain; 67,723 GET + 1,608 POST rows without.
- Formatter: `nix fmt -- <3 Nix files> --fail-on-change` → rc 0, `0 changed`; same for the six Markdown files touched (two runs, `0 changed`).
- TODO gate: `bash scripts/check-todo-system.sh` → rc 0 in all three runs (after the row edits, after the new upstream row, after the two harvested rows); no WARN names a row of this session; 133 DRIFT throughout, UNHARVESTED 98 / 99 / 98; open queue rows 3566 → 3571 against the ratchet cap of 3555 (WARN, over the cap before this session; +1 is this session's ready row).

**NOT verified here (and why):**

- The change running on the box: no deploy was fired (blocked, see (d) 1). Every "it works live" statement in this report is a prediction with a recipe, not an observation.
- The real `checks.dns-blocker-render` never ran to completion: it is red by design (see (d) 3) and could not even evaluate at 16:4x (SANE break). Its YAML-stage assert (`cfg["tracking_mode"] == "FULL"`, line 740) was therefore never executed; the config text was proven by the derivation read above instead.
- Whether the journal sidecar stores bodies at `FULL`: assumed (the batch writer mirrors every committed batch), not measured. The ~1 GB/day raw figure is a projection from one 15.3 h window on a Sunday.
- The upstream fix was not built: "drop the explicit import" is one line by reading the generator output, not a compiled proof.
- What `METRICS_ONLY` really stores: the option allows it; its storage contract at this upstream rev was not tested (only `METADATA_ONLY` was probed on the live DB).
- Other sessions' blockers were read, not worked: the eight stale vendorHashes (18:23 battery), the pressure gate, the freeze-67 fix. Not mine, not touched.
- `docs/services/dnsblockd.md` outside the two places I edited was not re-read for drift.

## Headline

- **The decision is executed in the tree:** evo-x2 renders `tracking_mode: FULL` since `1d55d8fe0` (20:53). The owner's dial is now the enum option `services.dns-blocker.trackingMode` instead of a hardcoded literal.
- **It is not live, and nothing else in the tree is either:** every deploy from the current lock dies building dnsblockd (`templ redeclared in this block`), after the vendorHash battery. The fix is one line in the upstream template plus a push and a lock float.
- **The privacy dial never protected DNS rows:** at `METADATA_ONLY` every queried domain was already on disk; the rung only hid it in the dashboard.
- **The guard I added guards nothing yet:** the eight legs sit inside a check that has been red on purpose for 22 days.

## a) FULLY DONE

| # | What | Proof |
| - | ---- | ----- |
| 1 | `services.dns-blocker.trackingMode` enum option (module default `METADATA_ONLY`, `NO_TRACK` not selectable, decrypt rung warning mirrored from upstream) replaces the hardcoded literal | `modules/nixos/services/dns-blocker.nix:599` (option), `:301` (render), `:1569` (warning); parse OK; formatter rc 0; commit `1d55d8fe0` |
| 2 | evo-x2 set to `FULL`; rpi3-dns untouched | `platforms/nixos/system/dns-blocker-config.nix:81`; rendered text `tracking_mode FULL`; leg "rpi3-dns must keep the METADATA_ONLY module default" passes |
| 3 | Eight eval-level legs + helper functions + YAML assert in `tests/test-dns-blocker-render.nix` (lines 166-194 helpers, 534-566 legs, 740 assert) | 8 of 8 pass standalone as committed; four mutations trip exactly their four legs; restore verified by sha256 |
| 4 | Full evo-x2 toplevel eval with the change | rc 0, frozen worktree `f6437ce9`, 1m42s |
| 5 | Decision record replaces the open memo | `docs/services/dnsblockd-tracking-dial.md` (history, mode table, where the rung is enforced, measured cost, verify recipe, dialling back) |
| 6 | Runbook + CHANGELOG | `docs/services/dnsblockd.md` (new tracking bullet; the decrypt paragraph no longer claims a wrapper-pinned rung); `CHANGELOG.md` entry "dnsblockd tracks at the `FULL` rung on evo-x2" |
| 7 | Two lessons in `docs/agents/nix-flakes.md` | read a rendered file without building it (`builtins.getContext` → `structuredAttrs.text`); `description = '''` parses green and only the formatter's diff shows it |
| 8 | TODO hygiene | decision row "dnsblockd: tracking dial …" ticked (`docs/todo/services.md:105`); paired row retitled to "dnsblockd first real policy config + trial blocklist promotion" on both surfaces; two `[blocked:push]` rows in `docs/todo/upstream.md`; gate rc 0 |
| 9 | Finding: DNS rows are not gated by the rung (upstream) | live read-only probe (130,669 of 130,669); code path `internal/server/dns_observer.go` `dispatchTrackCommand` sets `cmd.Domain` unconditionally; row queued upstream |
| 10 | Finding: dnsblockd build broken at lock rev `1bdb26e` | real build failure + generator reproduction + toplevel dry-run membership; row queued upstream with the precedent (2026-11-20, tip `232eab37`) |
| 11 | Cleanup | both throwaway worktrees removed (`git worktree list` clean of mine); upstream checkout untouched (0 changes after two throwaway worktrees) |

## b) PARTIALLY DONE

1. **The owner's actual want: dnsblockd running at `FULL`.** Works in the tree; not live. Remaining: upstream template fix → push → `nix flake update dnsblockd` → a deploy that gets through the battery → verification. Blocker: (d) 1 and (d) 2. Effort: S for the owner (one line, a push), then the deploy.
2. **Guard for the dial.** The legs are correct (proven) but live in a check that is red by design, so nothing enforces them. Remaining: move them into their own green check (harvested, queue row minted) or wait for the gateway ruling. Effort: S.
3. **Cost statement for `FULL`.** Row profile measured for one 15.3 h window (~0.5 GB of bodies per day raw, `/dashboard` and `/metrics` dominate); 24 h post-deploy growth and the journal question are open. Effort: S after the deploy.
4. **`METRICS_ONLY` in the enum.** Selectable, contract unverified (see scope line). Decide: keep, or drop until upstream gates the observer.
5. **Wording corrections made while writing this report.** Three surfaces said or implied the render check's red came from "stale legs since a 2026-11-10 disarm": `CHANGELOG.md`, `docs/services/dnsblockd-tracking-dial.md` and the upstream row. Corrected at 21:5x to "red on purpose since the 2026-11-07 gateway disable" with the decision row named. The chat summary of 21:2x still carries the wrong date and cannot be edited.

## c) NOT STARTED

1. Deploy + live verification of the rung. Not attempted on purpose: the build would die on dnsblockd and the battery on vendorHashes; another refused attempt adds load, not information. Harvested as `[blocked:deploy]`.
2. The upstream template fix and the DNS-row gating fix. Both need a push; agents never push. Rows exist.
3. Splitting the legs into their own green check. Harvested as `[ready]`; not done in this session because the session was told to stop at the report.
4. Body-capture exclusions for the dashboard's own traffic, or exposing `max_payload_bytes` in the wrapper. Proposal only; needs the (g) 1 answer.
5. Raising rpi3-dns. Deliberately not: not part of the owner's decision, different write budget. Question (g) 3.
6. A "Tracking rung" term in `docs/DOMAIN_LANGUAGE.md`. Skipped as scope creep.
7. The eight stale vendorHashes, the freeze-67 fix's deploy, the pressure gate: other sessions' lanes; read, not touched.
8. An addendum for this report in `docs/status/README.md`. Not written.

## d) TOTALLY FUCKED UP

1. **The tree cannot deploy, and the cause is upstream of this repo.** dnsblockd at lock rev `1bdb26e` fails its nix build (`templ redeclared in this block`), and the toplevel needs exactly that derivation. Severity: blocks every in-tree change, including the freeze-67 fix that the 20:31 report says must be live before the 00:00 scrub timers. Root cause: proven above (explicit import in the template + the generator's hoisted import). Mitigation: one line upstream, push, lock float. Second instance of the class (2026-11-20 was the first).
2. **The privacy stance documented since 2026-09-30 was not real for DNS rows.** "METADATA_ONLY stores no domains" was the memo, the test gate and the owner's belief; the live DB held every queried domain all along (5,468,130 of 5,468,840 DNS rows). Severity: trust. Nobody can say now what else relied on that claim. Root cause: the rung is consulted by the HTTP middleware and the read APIs, never by the DNS observer or the store. Mitigation: none needed on evo-x2 after `FULL` goes live; rpi3-dns still runs the filter-that-is-not-one. Fix row queued.
3. **The render fixture has been red on purpose for 22 days, and that blinds every leg in it.** The decision row says the red is the silent-flip-off tripwire doing its job. True, and it also means the allowlist-backup shape, rate limits, policies, trial blocklists, ECS, h3, pprof, rpi3 parity and LNA-policy legs, plus my eight, enforce nothing. Nobody reconciled the fixture with the disable. I added legs to a check without first asking whether the check can fail visibly. Mitigation: split the tripwire out, or the rung legs out (harvested).
4. **A lock wave at 15:00 stranded the tree in three classes at once:** the SANE brscan5 eval break (fixed by another session: `b6ecf837c` at 16:38 for the first line, `d272fb20d` at 16:49 through `overlays/shared.nix` for the second), the dnsblockd build break, and eight stale vendorHashes at 18:23. Every evo-x2 eval in every session was dead from 15:00:38 (`642188bca`) to 16:49:59 (`d272fb20d`): the 16:38 commit fixed only the first of two SANE lines, and my probe at that commit still failed on brscan5 (`toplevel-head.log`: rc 1 in 10 s; `baseline.log`: the render check died on the same error). The daemon commits lock waves without a build proof.
5. **My own mistakes this session (all mine, all disclosed):**
   - I ran an unplanned full-table scan on the live 4.8 GB `tracking.db`: my first probe compared text timestamps against epoch millis, so the filter matched every row (7,519,715) on a box with an IO-storm history. It completed (timing not measured), changed nothing, and I did not report it in the chat summary.
   - I typed `description = '''` (three quotes) into the option. Parse stayed green; the formatter turned it into a stray `'` line. I then chased a formatter bug that did not exist (three scratch reproductions and a bisect) before reading my own edit.
   - My proof harness lied to me three times: a success branch that never wrote `$out`, an expected string with `METADATA` for `METRICS`, and a documented recipe with `tr -d '\0'`. Each produced a false FAILED or an empty result; each was mine, not the system's. The recipe went into `dnsblockd-tracking-dial.md` before a known-value check and was fixed only after one.
   - My chat summary said the rendered config "differs from live in `tracking_mode` alone". It differs in two keys (`blocklist_mapping_file` too). And it dated the gateway disable to 2026-11-10; it was 2026-11-07.
   - I minted the templ-import row before searching by concept; the precedent row ("… regenerate `internal/server/views/*_templ.go` at the DECLARED generator …") sat 224 lines below. Cross-referenced after.
   - I lost track of the clock. Two `date` calls that I thought were about 45 minutes apart were four hours apart (16:41 → 20:40). My own jobs account for roughly 40 minutes of that; the rest I cannot attribute. Nothing broke, but my sense of "before midnight" was off by three hours, and my evals added load to a box that froze at 14:16.

## Self-review (the twelve questions)

1. **What did you forget?** To check deployability before building the change; to report the full scan; to search TODO rows by concept; to known-value-check the recipe; the clock; the DOMAIN_LANGUAGE term; the README addendum.
2. **Stupid that we do anyway (seen this session):** red is the steady state of five of nine workflows and of the render fixture, so red carries no signal; lock floats land unproven; a privacy dial documented for two months without one probe of the table it claims to protect; an owner TODO ("why not log all") sat in the module for weeks behind a rule that correctly forbade agents from acting on it, and nobody brought the one-line decision to the owner in all that time.
3. **Could have done better:** triage the outcome first (one `nix build --dry-run` and one look at the latest deploy log would have told me within five minutes that nothing can go live today, and the owner would have had the upstream blocker immediately); bound every DB probe by `rowid`; read my own diff before blaming a tool; fewer heavy evals (the TODO gate ran three times; the baseline run was wasted).
4. **Could still improve:** the split green check; the negative proof as a persisted mutation test instead of scripts in `~/.cache`; body-capture exclusions; decide `METRICS_ONLY`; the README addendum.
5. **Did you lie?** Not on purpose. Four statements were wrong when made and are corrected above: the "alone" sentence, the disable date, the memo's unverified `METRICS_ONLY` table row (removed), the verify recipe (fixed). All four were found by me, not by a reader.
6. **Less stupid:** outcome-first triage before any change that needs a deploy; never add legs to a check that is red; one probe of the table before writing "stores nothing"; lock floats need a build proof.
7. **Ghost systems:** yes, one: the render fixture is a guard that exists, is registered, is cited in three docs as "the guard", and cannot fail visibly. It should be integrated (made green and split) rather than removed: most of its legs are sound.
8. **Scope creep:** the SANE and templ investigations were needed for deploy feasibility but ran about thirty minutes past the point of decision. The two `nix-flakes.md` lessons are in scope (memory maintenance). The DOMAIN_LANGUAGE term was correctly skipped.
9. **Removed something useful?** The old memo's "Recommendation (agent's, non-binding): flip it" and its prepared-diff section are gone; both were obsolete once the owner decided. The owner's inline TODO comment is gone; it is resolved by the option and the decision record.
10. **Split brains:** (i) the rung lived in three places (module literal, test assert, memo) and now lives in four (option default, host setting, two test pins, decision record); the option is the single source for the render, the rest are pins, which is the intended shape. (ii) Upstream's default is `FULL`, this wrapper's default is `METADATA_ONLY`: two "defaults", by design, but worth a sentence in the option description. (iii) Not mine, noticed: `docs/services/dnsblockd.md` still describes the gateway and decrypt overlay as armed while the host config has it disabled since 2026-11-07.
11. **Tests:** the legs are proven both ways but not enforced; the negative proof is not persisted; the YAML assert cannot run while the fixture is red. Better: own green check, a persisted mutation test, and the eval-time config-text assert (the `getContext` recipe) so the render is checked without a build.
12. **Inherited claims re-verified:** the memo's mode table (source read: `internal/tracking/mode.go`), "domains not stored at METADATA_ONLY" (overturned by the live probe), "FULL needs a schema migration" (checked: `schema.sql` carries the header and payload columns unconditionally, no migration), "a typo would fail at startup" (now fails at eval, proven by the enum leg). Not re-verified: the 2026-11-28 `server_init` restart cost (cited from that report only).

## e) WHAT WE SHOULD IMPROVE

- **Outcome-first triage (process, minutes of cost, hours saved).** Before a change that needs a deploy: read the newest deploy log and run one `--dry-run`. Had I done that, the owner would have had the templ blocker at 16:40 instead of 21:25.
- **A check that is red on purpose must not carry anything else (design).** Split the gateway tripwire into its own check so the other legs enforce again; give the rung legs their own check meanwhile. Harvested.
- **Lock floats need a build proof before commit (pipeline).** The templ-regen class hit 2026-11-20 and 2026-11-29; the SANE class and eight vendorHashes came with the same wave. §11 catches it at deploy time, hours late, for every session at once. I did not check whether a row for this exists.
- **Never write "stores nothing" about a table without reading it (process).** One read-only `sqlite3 … mode=ro` query overturned a two-month-old claim. The same applies to the dashboard notice upstream.
- **Bound every production query (process).** `rowid > (select max(rowid) …) - N`, always; a wrong filter on an unbounded query is a full scan.
- **Known-value-check one-liners before they enter a doc (process, already an AGENTS.md rule).** The recipe failed its first real use.
- **Read your own diff before blaming a tool (process).** The formatter was right; the typo was mine.
- **Search TODO rows by concept, not by exact string (process).** The precedent row was there.
- **Payload capture scope (design, upstream).** `FULL` spends most of its bytes on the dashboard's own pages and Prometheus scrape bodies; an exclusion list for self-observability paths, or a rendered `max_payload_bytes`, would keep the value and drop the noise.
- **Tooling papercuts (seen, already documented in AGENTS.md):** `xargs` is blocked in yolo mode and the block aborts the whole typed script; `nix derivation show` has a `derivations` wrapper and keeps `writeText` content in `structuredAttrs.text` (now in `nix-flakes.md`).

## f) Next tasks

Eighteen real items; I did not pad to fifty. Impact / Effort / Category; "row" marks what is already in the TODO system.

| # | Task | Impact | Effort | Category |
| - | ---- | ------ | ------ | -------- |
| 1 | Land the one-line upstream fix (`query_log_page.templ` explicit import), push, `nix flake update dnsblockd`, re-prove the toplevel from a frozen worktree — unblocks every deploy, the freeze-67 fix and the `FULL` rung (row: `docs/todo/upstream.md`) | Critical | S | Bug, owner |
| 2 | Get a deploy through: the eight stale vendorHashes of the 18:23 battery (`scripts/fod-hash-diff.sh <log> --apply`) and the pressure gate — other sessions' lane, listed because nothing in-tree goes live without it | Critical | M | Bug |
| 3 | Deploy the `FULL` rung and verify it live (row, harvested: `[blocked:deploy]`) | High | S | Verification |
| 4 | Move the eight tracking-rung legs into their own green check (row, harvested: `[ready]`) | High | S | Quality |
| 5 | Rule on "Reconcile the dns-blocker render fixture with the gateway-disable decision": confirm-disable vs arm-restore (existing row) — also unblinds every other leg of that fixture | High | S | Decision, owner |
| 6 | dnsblockd upstream: gate DNS-row domains on the rung, or correct the client-page notice (row, minted this session) | High | M | Bug, upstream |
| 7 | dnsblockd upstream: payload-capture exclusions for `/metrics`, `/readyz`, `/health`, `/dashboard`, or expose `max_payload_bytes` in the wrapper (waits on (g) 1) | Medium | M | Feature |
| 8 | 24 h after the deploy: measure `tracking.db` + `journal.db` growth against the ~1 GB/day raw projection; check whether the journal stores bodies | Medium | S | Measurement |
| 9 | Persist the four-mutation proof as a real mutation test instead of `~/.cache` scripts (rides on 4) | Medium | S | Quality |
| 10 | Decide `METRICS_ONLY`: keep it selectable, or drop it until upstream gates the observer | Medium | S | Decision |
| 11 | Decide the rpi3-dns rung ((g) 3) | Medium | S | Decision, owner |
| 12 | Add "Tracking rung" to `docs/DOMAIN_LANGUAGE.md` | Low | S | Documentation |
| 13 | Replace the mangled `# atewayEnabled = ;` line in `platforms/nixos/system/dns-blocker-config.nix` with an explicit, attributed disable once 5 is ruled | Medium | S | Cleanup |
| 14 | Lock floats: a toplevel build proof before the daemon commits them (check for an existing row first) | High | M | Pipeline |
| 15 | dnsblockd upstream: make the regen gate fail at commit time (CI running the same `templ generate` + build), so a template defect never reaches SystemNix's lock (rides on 1) | Medium | M | Pipeline, upstream |
| 16 | `docs/services/dnsblockd.md`: reconcile the "gateway armed" wording with the 2026-11-07 disable once 5 is ruled (not verified beyond line 407) | Low | S | Documentation |
| 17 | Move or delete the one-off proof scripts under `~/.cache/dnsblockd-tracking-mode/` once 4 and 9 landed | Low | S | Cleanup |
| 18 | Add this report to `docs/status/README.md` as a live addendum | Low | S | Documentation |

**Harvest record (at authoring time).** HARVESTED: two rows from this section — 3 (`[blocked:deploy]`, library only, `docs/todo/services.md:844`) and 4 (`[ready]`, queue + library pair, `TODO_LIST.md:475` + `docs/todo/services.md:13`). Closed this session: one (`dnsblockd: tracking dial`, ticked); one retitled in place. Queue rows minted: 1 of 3 allowed. NOT HARVESTED, deliberately: 1, 2, 5, 6 (rows already exist; 1 and 6 minted earlier this session); 7 and 11 (wait on (g) answers; a row minted now would carry a guessed scope); 8 (executed by the row of item 3); 9 and 17 (ride on 4); 10 (one owner sentence decides it; recorded here); 12, 13, 15, 16, 18 (small, ordered behind items above; ROADMAP fuel until then); 14 (I did not check for an existing pipeline row and will not mint a possible duplicate).

## g) Questions I cannot answer myself

1. **How much of `FULL` do you want?** `METADATA_AND_DNS` lights every per-domain view and stores no headers or bodies. `FULL` adds redacted headers and bodies, and on this host that is about 0.5 GB of bodies a day, roughly four fifths of it the dashboard's own page and Prometheus scrape bodies. I cannot know your appetite for storing those; the measurements are in `docs/services/dnsblockd-tracking-dial.md`. If the answer is "domains only", the change is one line in `dns-blocker-config.nix` plus two test pins.
2. **Who lands the upstream template fix, and how?** I must not push, and I did not apply it in the dnsblockd checkout because its auto-commit daemon would commit it and I cannot tell whether that daemon pushes. Do you apply and push the one-liner yourself, or may I apply it locally and leave the push to you?
3. **Should rpi3-dns run at `FULL` too?** It is the failover resolver and stays at `METADATA_ONLY` on my decision: an SD-card host with its own write budget, and not part of your request. Whenever rpi3 answers, no per-domain history is recorded (and per (d) 2 the lower rung does not keep domains off the disk there either). I cannot weigh that trade-off for you.

## Corrections made while writing this report

- `CHANGELOG.md`: "armed-gateway legs … stale since the 2026-11-10 disarm" → "red on purpose since the 2026-11-07 gateway disable", decision row named, "correct but not enforced" added.
- `docs/services/dnsblockd-tracking-dial.md`: the Guard line now says the check is red on purpose and the legs are not enforced until it is green.
- `docs/todo/upstream.md`: the templ-import row now names the 2026-11-20 precedent row.
- Chat summary of 21:2x (not editable): the "alone" sentence and the 2026-11-10 date are wrong; this report supersedes them.

## Evidence index

All under `~/.cache/dnsblockd-tracking-mode/`: `final-worktree.summary`, `final-shared.summary`, `final-shared-asis.summary` (legs + config text), `final-mutation.run.log` + `mutation.clean.log` (negative proof), `toplevel-frozen.log` (rc 0), `toplevel-shared.log` (rc 102), `toplevel-dryrun.log`, `baseline.log` + `toplevel-head.log` (SANE break at `b6ecf837`), `todo-gate.log`, `todo-gate-final.log`, `todo-gate-report.log`, `fmt2.log`, `fmt-md2.log`; scripts `make-isolated.py`, `prove.sh`, `mutate-prove.sh`, and the sliced check `tracking-rung-isolated.nix`.
