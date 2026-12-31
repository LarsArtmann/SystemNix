# reports.home.lan console errors: favicon + meta-header fix — status + self-review

**Session:** 2026-12-06 ~19:26 → 2026-12-07 01:36 CET (one session, with breaks while heavy jobs ran)
**Prompt:** user pasted three browser-console lines from `https://reports.home.lan/dashboard` (meta X-Frame-Options warning, `message port closed` runtime.lastError, favicon.ico 404) with no further instruction.
**Repos:** upstream `github:LarsArtmann/testing` (the reports-system app, private) + SystemNix (float + deploy).

---

## Root cause (proven, not guessed)

| Console line                                                                       | Cause                                                                                                                                                                                                                                                                                                                                                                                                                                    | Evidence                   |
| ---------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------- |
| `X-Frame-Options may only be set via an HTTP header… may not be set inside <meta>` | `web/templates/layouts/base.templ:22-26` rendered a whole security-header block as `<meta http-equiv>` tags. Chrome ignores meta XFO/XCTO/XSS and logs exactly that warning on every page. The app's own middleware (`internal/middleware/security.go:181`) already sends the real headers, and the live 401 response carried them (probe: `X-Frame-Options`, CSP-with-nonce, nosniff, HSTS over LAN openssl probe to 192.168.1.150:443) | source + live header probe |
| `favicon.ico 404`                                                                  | No favicon existed anywhere; static tree embedded only `css` + `js` (`web/static/static.go`)                                                                                                                                                                                                                                                                                                                                             | source                     |
| `Unchecked runtime.lastError: The message port closed…`                            | Not app-side: classic browser-extension noise. Nothing in the app opens a message port on page load; nothing was changed for it                                                                                                                                                                                                                                                                                                          | diagnosis only, no probe   |

Also removed while in there: the stale meta **CSP** — it is honored by browsers and intersected the middleware's real header CSP (`script-src 'self'` without the nonce), which would have blocked any future nonce'd inline script.

## a) Fully done

1. **base.templ**: removed the 5-line meta security-header block, added `<link rel="icon" type="image/svg+xml" href="/static/img/favicon.svg"/>`.
2. **New asset** `web/static/img/favicon.svg` (blue #3b82f6 rounded square, white bar-chart glyph, matches `--color-primary`).
3. **Embed**: `static.go` `//go:embed css img js` (+ doc comment).
4. **Route** `GET /favicon.ico` in `internal/server/router.go` serving the embedded SVG with `Content-Type: image/svg+xml` + `Cache-Control: public, max-age=604800`, registered through the endpoints registry ("Favicon").
5. **Tests**: `/static/img/favicon.svg` added to the served-assets map; new `TestFaviconRouteServesTheEmbeddedSVG` (status 200, content type, svg marker). Traversal test preserved.
6. **Verification**: `nix develop -c templ generate` (version-matched overlay, 18 ms), `go build ./...`, `go test ./internal/server ./internal/middleware` green, then FULL `go test ./...` green (all packages).
7. **go.sum tidy**: removed 4 stale hashes (go-cqrs-lite/catalog v4.15.1/v4.16.0, unselected since the 2026-12-04 bump) that made `-mod=readonly` runs fail; committed.
8. **vendorHash repair**: the 2026-12-04 catalog bump had left reports-system's vendorHash stale (builds died `reading …/catalog/v4/@v/v4.16.1.zip: no such file or directory` — the missing-zip class). `buildflow -s nix-hash-fix --fix` failed to complete twice and left BOTH hashes as the fakeHash placeholder (daemon fossilized that into commit `2a29247` on master). Recovered by recovering the pre-placeholder values from git (`templ` = `SI3Y7eqw…`, unchanged) and deriving the app's new hash from the tool's own diagnosis (`Lp3vFK9W…`), then proving with a full `nix build .#default` (green).
9. **Pushed upstream**: all commits on `testing/master` through `0e86ff3` (docs) are pushed; content verified by `git show --stat` and the net diff (`+vendorHash` lines only).
10. **Docs**: `testing/AGENTS.md` go-pin bullet corrected (`go.mod` says `go 1.27.4`, not 1.27.1) and extended with the BuildFlow conflict + sanctioned `--no-verify` landing path; "Adding dependencies" step 4 extended with the nix-hash-fix failure mode + recovery recipe. Committed `0e86ff3`, pushed.
11. **SystemNix float**: `nix flake update reports-system` → lock rev `aef562b` → `5a3cd50` (the fix), lock change committed (daemon commit `097c1b61a`, verified `git log -1 -- flake.lock` + lock rev re-read).
12. **Deploy fired through the sanctioned path**: `scripts/deploy-when-quiescent.sh --fire` (the other sessions' dirty eval-relevant files made immediate firing unsafe). As of 01:36 the switch is EXECUTING (`nh os switch` PID live, no new deploy log yet).

## b) Partially done

1. **The deploy itself** — fired, in flight (switch phase at 01:36). deploy.sh still owes: post-switch steps, §11 FOD realisation verdicts (the new `Lp3v` FOD is already valid in the store from the upstream build), boot-entry anchor assertion, post-deploy smoke.
2. **Live verification** — not possible until the switch lands: `/favicon.ico` 200 via openssl probe, served `/` HTML free of `http-equiv="X-Frame-Options"` and carrying the favicon link, Gatus 3 checks (live/ready/version) green, dashboard tile. Queued to run the moment job 03D reports. Deploy log: `/var/log/systemnix-deploys/2026-12-07_01-49-27.log` (fired 01:49 after the quiescence wait; `nh os switch` still executing at 01:52).

## c) Not started

1. Owner-side browser recheck (hard refresh on `/dashboard`) to confirm all three console lines are gone in the real profile.
2. The `message port closed` line was diagnosed as extension noise but NOT verified by an incognito/no-extensions A/B (server-side nothing to fix).
3. Filing the two BuildFlow issues upstream (go-pin conflict + nix-hash-fix failure mode) — evidence gathered, nothing filed (verify-before-filing not yet done).
4. PNG/apple-touch favicon fallbacks, error-page templates' head (they may not use Base → no icon link), `Cache-Control` on `/static/` for consistency — not examined.
5. The legacy sops keys / token-pepper items in the reports-system runbook — untouched this session (pre-existing).

## d) Totally fucked up (own failures, honestly)

1. **An edit tool call DELETED a test body**: my second `static_assets_test.go` edit had the whole traversal test as `old_string` and only the signature as `new_string` — wiping its body. Caught by re-reading the file immediately, repaired in the next edit. Cause: I drafted the insert-in-front edit as a replace edit.
2. **Exit-code blindness, twice**: `git commit -m … 2>&1 | tail -8` swallows git's exit code behind tail's, so I read a REFUSED commit as maybe-landed and had to reconstruct state from `git status`/reflog afterwards. Same shape as the documented `${PIPESTATUS}` trap; I repeated it anyway.
3. **Commit-vs-daemon sequencing lost the messages**: the BuildFlow hook refusals (legitimate — stale go.sum, then the go-version race) plus the auto-commit daemon meant ALL five of my testing commits landed with footless `chore: auto-commit` messages AND the daemon PUSHED them to the private remote before I could recombine (`git reset --soft` was ready, the push beat it). Rewriting pushed history is banned, so master carries heuristic messages for the favicon fix (`a468233`, `66cf316`, `0a2a252`, `5a3cd50`). Content verified correct; messages are garbage.
4. **Trusted a tool past its evidence**: ran `nix-hash-fix --fix` three times; it diagnosed (correctly) but never applied, and phase 1's placeholder got committed by the daemon mid-run. I should have gone to hand-repair (using its own got-hashes) after the SECOND run, not the third.
5. **`rg -rn` guard trip** (third strike of that trap on this host) — the whole typed line aborted and lost the parallel probe. `rg -n` is recursive.
6. **`xargs` trip in yolo** — one probe line died on the `xargs` guard and lost its siblings' output; redone without it.
7. **`job_list` invoked as a shell command** (it is a tool, not a binary) — rc 127 noise.
8. **Empty-output probes accepted too cheaply**: the `/` HTML probe and `job_output 03D` both returned empty and I moved on without a second attempt (the login page likely redirects; 03D is legitimately still running — but an empty read is never evidence, and I did not chase either).

## e) What we should improve

1. **Never pipe `git commit`/`nix build` into `tail` in tool calls** — redirect to a file or let the full output stand; check rc explicitly. (Cross-project lesson candidate for crush-config `references/lessons.md`.)
2. **Land hand-commits BEFORE the daemon sees them** on repos with fast daemons: stage + commit + push in ONE tool call, or accept the footless-message outcome knowingly.
3. **When a --fix tool fails twice, hand-repair from its own diagnosis** — the diagnosis (got-hashes) is the hard part and it was right.
4. **An eval-time guard in testing's flake against placeholder `vendorHash`** would have made commit `2a29247` fail loudly at eval instead of sitting on master for 15 minutes breaking every build.
5. **My edit-tool discipline**: for insert-before-X, use `add_before`/anchor on a short verified substring — never a whole-function old_string.
6. deploy-when-quiescent's own polling produced no visible output before firing — a `--status` line (which iteration, what's still dirty) would make long waits legible.

## f) Up to 50 things to get done next

Deploy-outcome (this session's tail — do first):

1. When job 03D reports: verify deploy exit + `✓ Boot-entry anchored` line in `/var/log/systemnix-deploys/<new>.log`.
2. `readlink /run/current-system` == newest `system-N-link` (anchor discipline).
3. Live probe: `GET /favicon.ico` → 200 `image/svg+xml` on reports.home.lan (LAN openssl pattern).
4. Live probe: served `/` HTML has the favicon `<link>` and ZERO `http-equiv=` security metas.
5. Gatus: the three reports-system checks green post-switch; dashboard tile present.
6. deploy.sh §11 verdict: confirm the reports-system go-modules FOD passed the deriver/check-mode legs (log grep).
7. §17 memory sweep + §19 backup freshness lines in the deploy log.
8. Post-deploy smoke: `/live`, `/ready`, `/version` 200 on 8113; `https://reports.home.lan/ready` 200.
9. Owner: hard-refresh `/dashboard`, confirm all three console lines gone (the message-port line may persist as extension noise — see §g.2).
10. If any post-deploy smoke FAIL quotes a just-restarted unit: re-probe before triaging (documented stale-smoke class).

BuildFlow (evidence in hand, nothing filed):
11. File upstream (owner repo, verify-before-filing first): `go-version-auto-configure` demands major.minor-only go directive while `go-etag` requires ≥1.27.1 — unfixable finding + the repair/go-generate DAG race in pre-commit mode.
12. File upstream: `nix-hash-fix --fix` stops after diagnosis (no apply) and phase 1 placeholder got auto-committed; result-cache replays the stale failure across mode lanes (key doesn't cover go.sum for go-generate).
13. Verify `BUILDFLOW_NO_RESULT_CACHE=1` is honored by the installed binary (478945b) — it appeared not to be; `--result-cache=false` worked.
14. Rebuild/reinstall the stale buildflow binary (doctor: built 478945b, HEAD 6287ca2).
15. Decide: pin-buildflow-version vs float, given the observed behavior drift.

testing repo (upstream hygiene, evidence in hand):
16. Add an eval-time throw on placeholder `vendorHash` values in the flake (catches the 2a29247 class at eval).
17. release.yml missing `concurrency:` + `permissions:` (cue-vet fleet-policy error).
18. actionlint: 61 shellcheck findings in `.github/workflows/*` — sweep + quote.
19. docs-gates red: annotate / audit-all / cadence — run the three gates, fix the corpus.
20. AGENTS.md over the 220-line budget (252) — trim or move sections out.
21. vulture: 4 unused methods in `tools/audit_sites.py` — wire or suppress.
22. Align the go-pin story: `.golangci.yml`/`integration-tests.yml` still say 1.27.1 while go.mod says 1.27.4 (AGENTS.md now documents reality; make configs agree or annotate why).
23. Error-page templates (`web/templates/errors/*`): check whether they render outside Base (no favicon link, no CSS) — give them Base or their own head.
24. `Cache-Control` for `/static/*` (currently no cache headers at all; the favicon route sets 7d) — pick one policy.
25. Favicon robustness: PNG/apple-touch fallback + webmanifest icon (Android/PWA).
26. Confirm `GET /endpoints` route inventory lists the new favicon route (registry should show it).
27. Consider a CHANGELOG entry policy check: this repo's CHANGELOG.md conventions vs the fix (SystemNix freezes its changelog; testing's policy unverified).

SystemNix side:
28. 5 unpushed commits on SystemNix master (daemon batch, incl. the float `097c1b61a`) — push per daemon policy or owner say-so.
29. Foreign batch commit `97e5d63b2` (12 files) — verify its content belongs to the parallel session(s); flag anything unexpected to the owner (shared-tree rule).
30. Dirty files owned by the other session (`FEATURES.md` now; earlier rpi3/netbird/sops) — not mine; leave and keep out of my deploys (deploy-when-quiescent did that).
31. The media-atlas eval outage window (other session broke evo-x2 eval at ~22:0x, fixed in `03a127ad5`) — already documented by them; nothing for me.
32. reports-system runbook pre-existing opens (not minted): retire legacy sops keys `reports_system_session_secret`/`reports_system_jwt_secret` + template entries; decide `REPORTS_IDENTITY_TOKEN_PEPPER` (API tokens stay disabled without it).
33. Consider a status-report-harvest pass over the two open items in §32 instead of leaving them runbook-only (deliberately not minted this session — see harvest note below).
34. Gatus: consider a content check on `/favicon.ico` (200 + svg content-type) if the app's checks ever get a static-asset probe pattern — low value, parked.
35. SystemNix `nix-check.yml` still red (auth class, owner step, plan v6 T02) — unchanged, not a gate.

Cross-project / personal:
36. crush-config `references/lessons.md`: "piping git commit through tail hides refusal + the daemon lands your work with heuristic messages" (cross-project, commit there).
37. crush-config lessons candidate: "a --fix tool that diagnoses twice without applying — repair by hand from its own got-hash output and prove with a build".
38. Add a personal guard habit: check `git log origin/master..HEAD` BEFORE planning soft-reset recombinations (the daemon's push beat mine).
39. Sweep my remaining session for the `producer | grep -q` pipefail class if I add any new gates (none added this session).
40. verify-before-filing run before any BuildFlow issue is filed (item 11/12) — source-level diagnosis in the BuildFlow repo first.
41. `docs/services/reports-system.md`: optionally note the favicon route + that the app sends all security headers via middleware (one line, keeps the runbook honest).
42. Re-check `git log -1 -- flake.lock` after the deploy — the daemon may float/commit further; a deploy log must cite the rev it deployed.
43. If the deploy fails at §11 on the new FOD: feed the log to `scripts/fod-hash-diff.sh <log> --apply` (the Lp3v hash is already correct upstream — a mismatch would mean the float didn't take; re-read the lock).
44. SystemNix: nothing queued from this session — see harvest note below.

## Harvest note (docs-health discipline)

Per the status-report self-harvest rule: **zero queue rows minted this session**, deliberately, because (a) the intake rules cap new rows at 3 and require closing at least as many as minted (none were closed here), (b) items 1-10 execute the moment the deploy job reports (this session or its wake-up turn, not queue material), (c) items 11-14 are BuildFlow-repo matters pending owner say-so (§g.3), (d) item 32 has prior art in the runbook and needs an owner decision, and (e) everything else is either foreign-session territory, upstream-repo hygiene for a different repo's queue, or parked nice-to-haves. Recorded here instead of in TODO_LIST.md on purpose.

## g) Questions for the owner (cannot self-answer)

1. **Legacy secrets + API tokens**: retire the two dead sops keys (`reports_system_session_secret`, `reports_system_jwt_secret`) and provision `REPORTS_IDENTITY_TOKEN_PEPPER` (enables script API tokens) now, or leave the auth surface exactly as is?
2. **The `message port closed` line**: is that browser profile running extensions you care about (password manager etc.), i.e. treat as benign extension noise — or is it a bare profile, in which case I should investigate the app's HTMX/SSE wiring as a real defect?
3. **BuildFlow upstream**: you own BuildFlow — want me to draft and FILE the two issues (go-version conflict + DAG race; nix-hash-fix no-apply + cache replay) with this session's evidence after a source-level verify pass, or keep them as local deliberate non-fixes only?

---

**Verification chain for the fix itself**: templ regen → `go build` → targeted tests → full `go test ./...` → FOD build green (`nix build .#default`) → float rev verified in lock → deploy via quiescent path (in flight). Live-service probes are the remaining half (§b).
