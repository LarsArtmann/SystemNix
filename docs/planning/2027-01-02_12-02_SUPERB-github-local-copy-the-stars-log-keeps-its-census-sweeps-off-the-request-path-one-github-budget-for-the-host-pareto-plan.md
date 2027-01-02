# SUPERB Pareto plan: a local copy of GitHub — the stars log keeps its census and sweeps off the request path, the token opens the budget, one owner of the host's GitHub reads

**Date:** 2027-01-02 12:02 CET (`date` CLI)
**Tree baseline:** SystemNix `master` at `2024f1d6c`, one commit ahead of origin, a clean worktree; stargazer-log `master` at `3abda8f`, equal to its origin; go-github-kit `a393209`; go-localsync `a8ee54e`; github-local-sync `1f8bdac` (private); standard-bug-tracking-schema `84371f12`.
**Live baseline (read at 11:41):** generation 1113 (`90faf514e`). `stargazer-log.service` runs with the placeholder in `stargazer_log_github_token`, so every census probe answers 503 and the page carries the banner of the anonymous budget: `rate limit exceeded: reset in 49m19s at 2027-01-02T05:50:31Z, exceeding max wait 15m0s`.
**Prior plans and reports read for Step 0:** the runbook [stargazer-log](../services/stargazer-log.md); the brainstorm notes [a local copy of GitHub](../brainstorming/2027-01-02_github-local-copy-rate-limit.md) and [the two-way issue sync](../brainstorming/2026-10-16_two-way-github-forgejo-issue-sync.md); [the Forgejo primary plan](2026-09-18_16-44_FORGEJO-PRIMARY-STAGED-FOUNDATION.md) (D2: GitHub stays a read-only push mirror; D7: continuous bidirectional issue sync deferred); the library rows 499 and 500 of [upstream](../todo/upstream.md), 1560 of [services](../todo/services.md) and the queue row "Two-way GitHub↔Forgejo issue sync"; stargazer-log's own rows T-23 and T-24, its `AGENTS.md`, `internal/stars` and `internal/api`; GitHub's three documentation pages (rate limits, best practices for integrators, starring), read through search agents between 06:30 and 11:20.
**Method:** the pareto-planning skill, with three divergences the owner's prompt asks for: Markdown instead of the skill's HTML report, steps of at most 12 minutes instead of 15, and the prompt's file name.
**Revised:** 2027-01-02 13:49 CET, on the owner's "last change to improve": eight corrections from a re-read, listed under [What the second pass changed](#what-the-second-pass-changed).

## Request

The owner pasted the stars log's banner and asked to look again at go-github-kit, github-local-sync and standard-bug-tracking-schema, "to have a local copy of everything going on on GitHub so we can be more ratelimit effient". Then the SUPERB prompt: find the 20 % that deliver 80 % of the result, the 4 % that deliver 64 %, the 1 % that deliver 51 %, and the rest to reach 100 %; a comprehensive plan of tasks of 30 to 100 minutes that includes every open item, sorted by importance, impact, effort and customer value; every task broken into steps of at most 12 minutes; both reported as tables; the plan written with an execution graph; committed and pushed.

## What was found (the planning read, in six lines)

1. **Why the page is red.** The token behind the stars log is the placeholder, so its sweep is anonymous: 60 requests an hour, counted per address and shared by every anonymous caller of evo-x2. A cold sweep needs more, and GitHub counts an anonymous `304` like any other request, so the sweep cannot creep forward: at each hourly reset it spends the host's budget and fails. The census and the ETags live in memory, so every restart pays the cold sweep again.
2. **go-github-kit** is the transport kernel (rate gate, retry, ETag cache, pagination, App auth). Its ETag cache is in memory with 256 entries, the oldest evicted: past 256 pages a sweep never hits. It has no "changed since" helper and no GraphQL.
3. **go-localsync** is the SDK for a local-first mirror of a paginated API (provider contract, incremental sync, tombstones, SQLite). One provider exists: the owner's event stream.
4. **github-local-sync** is the app on it (a one-shot or interval sync of that stream and a dashboard): private, deployed nowhere, on the v4 CQRS stack with its v5 migration open.
5. **standard-bug-tracking-schema** is the issue vocabulary and a sync engine with ETags on disk; its live API clients are planned and it has no Forgejo leg.
6. **On evo-x2 three units list the repositories on their own:** `forgejo-github-sync` (hourly, a token that reads private repositories and eight organizations), `stargazer-log` (anonymous, the owner's public repositories) and `mr-sync` (its own token file). Nobody keeps the repository catalog, the stargazers, the issues, the PRs or the notifications.
7. **Who else spends the anonymous budget of evo-x2:** the monitor's probe "External HTTPS" (`api.github.com/zen`, every five minutes, no token). nix reads GitHub through its access token (set on this host; the value was not read) and the Forgejo scripts send theirs, so those two are not affected. The stars log's burn at each hourly reset leaves the monitor's probe the rest of that hour.

So the first slice of the local copy is the reader that already fails, the stars log; the mirror for the rest waits for a second reader and one decision of the owner (G3).

## The result this plan buys, and how each part is measured

The outcome: the stars page shows a true census and is watched, the census survives every restart, an hour costs a handful of requests, nothing waits on a sweep, and the host has one owner of its GitHub budget with a copy for the next reader. Five checks, each binary, with the share of the result it carries (my estimate):

| Check                    | True when                                                                                                                                                                            | Share |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ----- |
| C1 the census is true    | `/api/stars` answers 200 behind the owner's token with counts above zero; the census check is green under its plain name and pages again                                             | 45 %  |
| C2 it survives a restart | after a switch the first `/api/stars` answers 200 with a `fetchedAt` older than the unit's start, and the journal shows no GitHub request before the loop's tick                     | 20 %  |
| C3 it is cheap           | a warm sweep asks for the list pages and the pages of the repositories whose count moved (the stand-in's request log proves the rule); anonymous mode sends nothing after its first rate-limited sweep | 15 %  |
| C4 nothing waits on it   | `GET /` and `/api/stars` answer under a second while a sweep hangs; a stale census is served with its age and `Retry-After`                                                          | 10 %  |
| C5 one budget owner      | G3 is answered and the mirror's first slice serves the stars log from the local copy, or the owner defers it with a written reason                                                   | 10 %  |

## Step 1: the Pareto breakdown

**The 1 % (the token: T01 to T05, about three hours, two moves the owner's): about 45 %.** One fine-grained token, pasted in sops by the owner; the switch that renders it is any session's deploy; one line removed from the module, carried by the next switch. It buys C1 whole: the page green, the census check paging again, the host's anonymous budget left to others.

**The 4 % (the census on disk and the sweep off the request path: T06 to T11, about seven hours in stargazer-log): about 75 %.** One JSON state file written atomically after every sweep and loaded at every start; one loop that sweeps on start and behind the TTL; a wire that says how old the census is and answers 503 past a maximum age. It buys C2 and C4 and closes stargazer-log's row T-23.

**The 20 % (the sweep that asks only for what moved, and SystemNix's half: T12 to T17, about eight hours and two deploys): about 90 %.** The list is read, and only the repositories whose star count moved are read after it; an anonymous sweep that met the limit stops for good until a token arrives, instead of paying again at every reset; the unit gets its state directory, the tests their legs, the runbook its truth, the lock its float. It buys C3 and makes C1 to C4 true on the host.

**The other 80 % of the work (T18 to T27, about eleven hours behind one decision): the last 10 %.** What a sweep costs on the wire, the token's life, the backup question, the mirror's decision record, the mirror itself in two slices, its place in SystemNix and its two readers. It buys C5 and the hygiene that keeps the next reader from paying again.

## The gates only the owner opens

| Gate   | The question                                                                                                                                                                                 | Unlocks       |
| ------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------- |
| G1     | one fine-grained token for the read-only consumers (the stars log, later the mirror), separate from `forgejo-github-sync`'s, which reads private repositories                                | T02           |
| G2     | the token minted on the owner's own account (Metadata read, the account's repositories) and pasted under `github_token` of the sops file, in the owner's terminal; the value never elsewhere | T03           |
| push   | the go-ahead to push stargazer-log's stage to its origin, or that repository's own policy says a session pushes its own work                                                                 | T14, T15, T16 |
| G3     | the mirror's home: a new public service from `go-service-template` (recommended), or github-local-sync once it is public; and its first sources                                              | T23 to T26    |
| create | the owner creates the public repository of G3's first answer                                                                                                                                 | T23           |

## How to start

- **Now, with no gate:** T06 and T07 in stargazer-log, and T21 (the G3 draft).
- **The owner, in minutes:** T01 and T02. The committed secret is rendered by the next switch of any session (several a day on this box), so T03 needs a deploy of its own only when none comes.
- **Until the token, or the float that carries T13:** the stars log spends the anonymous budget at each hourly reset, and the monitor's "External HTTPS" probe shares that budget.

## Step 2: the comprehensive plan (27 tasks, 30 to 100 minutes each, sorted)

Columns: tier (1 to 4), who does it (me; owner), minutes (estimates under this box's load: a deploy's battery alone runs 45 to 60 minutes), impact (1 to 5: the share of the result it delivers or unlocks), effort (1 to 5), value (1 to 5: what the owner sees), after (the tasks it waits for), and the proof that it is done. T06, T07 and T21 wait for no gate and may start before the token.

| #   | Task                                                                                                                                                                                                    | Tier | Who   | Min | Impact | Effort | Value | After          | Done when                                                                                                                                              |
| --- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---- | ----- | --- | ------ | ------ | ----- | -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| T01 | G1 answered: one fine-grained token for the read-only consumers, separate from the sync's                                                                                                               | 1    | owner | 0   | 5      | 0      | 5     | none           | the answer names the scope: the owner's own account, Metadata read, the account's repositories                                                         |
| T02 | G2: the token minted and pasted under `github_token` of `platforms/nixos/secrets/stargazer-log.yaml` through sops, in the owner's terminal; the file committed                                          | 1    | owner | 15  | 5      | 1      | 5     | T01            | `git log -1 -- platforms/nixos/secrets/stargazer-log.yaml` names a commit younger than the edit; `git status --short` prints nothing for the file      |
| T03 | The switch that renders the token: the next deploy of any session, else this session's by the ritual (frozen worktree, identity proof, foreground)                                                                                                           | 1    | me    | 90  | 5      | 3      | 5     | T02            | `deploy exited code=0` with its summary line; profile, running system and boot entry agree                                                             |
| T04 | Read the first authenticated sweep                                                                                                                                                                      | 1    | me    | 30  | 4      | 1      | 5     | T03            | `/api/stars` 200 with the owner and counts above zero; no line about a missing token in the journal; the banner gone from the page                     |
| T05 | Drop `knownRed` from the census check, give it its alert back, close row 1560 (its switch may ride any deploy of the day)                                                                               | 1    | me    | 100 | 4      | 2      | 4     | T04            | the census check green under its plain name on three reads; no failure line in the monitor's journal; row 1560 and the runbook's token section updated |
| T06 | The decision record and the vocabulary in stargazer-log: the state file, the loop, the age contract                                                                                                     | 2    | me    | 30  | 3      | 1      | 2     | none           | `docs-gates run .` green; "state", "census age" and "max age" defined                                                                                  |
| T07 | A stand-in GitHub for the tests: an `httptest` server over a fixture, with `If-None-Match`, a request log and knobs                                                                                     | 2    | me    | 60  | 4      | 2      | 2     | none           | one test reads today's cold sweep through the stand-in and asserts its request log                                                                     |
| T08 | The state file: versioned JSON, atomic write, load at start, a torn file moved aside                                                                                                                    | 2    | me    | 90  | 5      | 2      | 4     | T06            | the tests of the round trip, the torn file, the newer version and the read-only directory pass                                                         |
| T09 | The service serves the state: the census saved after each sweep and loaded at start; `Snapshot` never sweeps                                                                                            | 2    | me    | 60  | 5      | 2      | 4     | T08            | a second service over the same directory answers the first's census with zero requests to the stand-in                                                 |
| T10 | The loop: one sweep on start and behind the TTL; `Refresh` triggers and waits at most ten seconds, then 202 with `Retry-After`; the loop ends with the drain                                            | 2    | me    | 90  | 5      | 3      | 4     | T09            | `GET /` and `/api/stars` answer under a second while the stand-in holds a request                                                                      |
| T11 | The wire and the page: `fetchedAt`, `stale` and `lastError` in the body, the age in a header; 200 within `APP_STARS_MAX_AGE` (default 1h), else 503 with the body and `Retry-After`; a banner per state | 2    | me    | 90  | 4      | 2      | 4     | T10            | a route test and a rendered banner for each of the four states                                                                                         |
| T12 | The incremental sweep: the list, then only the repositories whose count moved, every page of each; a repository gone from the list keeps its events; one at the page cap is merged, never replaced, and marked `truncated`                                                     | 3    | me    | 100 | 5      | 3      | 4     | T07, T11       | the stand-in's log: a warm sweep asks for the list pages alone; one new star asks for that repository's pages                                          |
| T13 | The anonymous stop: a rate-limited anonymous sweep is written to the state, and nothing anonymous is sent again until a token arrives or a sweep is forced; the banner says why                                                                     | 3    | me    | 45  | 3      | 1      | 3     | T10, T12       | a test with the stand-in's 403: one request, then none, across a second service over the same state                                                                                     |
| T14 | Upstream docs and gate: README, FEATURES, STACK, CHANGELOG, TODO_LIST (T-23), the dev gate, lint by hand, pushed, CI green                                                                              | 3    | me    | 60  | 3      | 2      | 3     | T12, T13, push | `git ls-remote origin refs/heads/master` names the pushed commit; the gate's summary green; CI green on that commit                                    |
| T15 | SystemNix: `StateDirectory`, the `maxAge` option, the unit's comment, the census check's timeout, the two tests' legs                                                                                   | 3    | me    | 90  | 4      | 2      | 3     | T14            | `stargazer-log` and `stargazer-log-vm` green from a clean worktree of the edit                                                                         |
| T16 | SystemNix: float stargazer-log by the lock ritual, deploy, read the first switch and a second one                                                                                                       | 3    | me    | 100 | 5      | 3      | 5     | T15            | the lock at or after the pushed rev; two `deploy exited code=0`; the census served after the second switch; `/app.css` 200                             |
| T17 | SystemNix docs and rows: the runbook, the routing row, the domain language, rows 499 and 500, the `sops.nix` comment, CHANGELOG                                                                         | 3    | me    | 60  | 2      | 1      | 2     | T16            | `bash scripts/check-doc-links.sh` OK; the rows read `[x]`; the TODO gate's WARN count not higher                                                       |
| T18 | What a sweep costs, on the wire: `lastSweep` (requests, cache hits, duration, budget left) in the state and on `/api/status`; the census check's body conditions                                        | 4    | me    | 90  | 2      | 2      | 2     | T16            | `/api/status` names the last sweep's request count; the check fails on a census of another owner                                                       |
| T19 | The token's life: its expiry date in the runbook's live section, a `[watch]` row with the date, the rotation steps read against the launcher                                                            | 4    | me    | 30  | 1      | 1      | 1     | T05            | the row and the date in the runbook                                                                                                                    |
| T20 | Is the state file backed up? No: it is derived from GitHub and one cold sweep rebuilds it; written in the runbook and on the data-ownership page                                                        | 4    | me    | 30  | 1      | 1      | 1     | T16            | both documents say why it is in no backup set                                                                                                          |
| T21 | G3 prepared: the decision record for the mirror's home, its sources, its token and its first reader, as a draft in the brainstorm note                                                                  | 4    | me    | 60  | 2      | 2      | 1     | none           | the draft answers the four open questions of the brainstorm note                                                                                       |
| T22 | G3 answered: the mirror's home and its first sources                                                                                                                                                    | 4    | owner | 0   | 3      | 0      | 3     | T21            | the answer is written                                                                                                                                  |
| T23 | The mirror, slice 1: the public repository from the template, STACK.md, the catalog source over go-localsync's provider contract, SQLite through its engine                                             | 4    | me    | 100 | 3      | 4      | 2     | T22, create    | the flake builds; a provider test syncs a fixture catalog twice and asks for nothing the second time                                                   |
| T24 | The mirror, slice 2: the stars source, the event stream source, the loop on one budget, the loopback API with the age contract                                                                          | 4    | me    | 100 | 3      | 4      | 2     | T23            | the same fixture served to a reader; the request log of a warm cycle                                                                                   |
| T25 | The mirror in SystemNix: port, module, credential, registry row, checks, tile, VM test, runbook, vocabulary                                                                                             | 4    | me    | 100 | 3      | 3      | 3     | T24            | the checks green; the battery's new row green after the deploy                                                                                         |
| T26 | The readers: the stars log reads the mirror and drops its token file; mr-sync reads the catalog and drops its token                                                                                     | 4    | me    | 100 | 3      | 3      | 3     | T25            | the stars log answers with the mirror stopped (stale, with its age); mr-sync's unit exports no GitHub token                                            |
| T27 | The rest, recorded: the closing status report with every item's state and row; issues, PRs and notifications left to the two-way row's own plan                                                         | 4    | me    | 60  | 1      | 1      | 1     | T26            | the report's section names every open item with its row                                                                                                |

## Execution graph

```mermaid
flowchart TD
  subgraph A["Tier 1, the 1 percent: the token, about 45 percent of the result"]
    direction TB
    G1{"Owner G1: one read-only token, separate from the sync's"}
    G2["Owner G2: mint it and paste it in sops"]
    T03["T03 the switch that renders the token, 90 min"]
    T04["T04 read the first authenticated sweep, 30 min"]
    T05["T05 drop knownRed, close row 1560, 100 min"]
  end
  G1 --> G2
  G2 --> T03
  T03 --> T04
  T04 --> T05
  subgraph B["Tier 2, the 4 percent: the census on disk, to about 75 percent"]
    direction TB
    T06["T06 decision record and vocabulary, 30 min"]
    T07["T07 stand-in GitHub, 60 min"]
    T08["T08 state file, 90 min"]
    T09["T09 the service serves the state, 60 min"]
    T10["T10 the loop, 90 min"]
    T11["T11 wire, age contract, banners, 90 min"]
  end
  T06 --> T08
  T07 --> T09
  T08 --> T09
  T09 --> T10
  T10 --> T11
  subgraph C["Tier 3, the 20 percent: cheap, and SystemNix, to about 90 percent"]
    direction TB
    T12["T12 incremental sweep, 100 min"]
    T13["T13 the anonymous stop, 45 min"]
    PUSH{"Owner: push stargazer-log"}
    T14["T14 upstream docs, gate, push, CI, 60 min"]
    T15["T15 SystemNix: StateDirectory, maxAge, tests, 90 min"]
    T16["T16 float, deploy, two switches read, 100 min"]
    T17["T17 SystemNix docs and rows, 60 min"]
  end
  T11 --> T12
  T12 --> T13
  T13 --> T14
  PUSH --> T14
  T14 --> T15
  T15 --> T16
  T16 --> T17
  subgraph D["Tier 4, the other 80 percent of the work: the last 10 percent"]
    direction TB
    T18["T18 what a sweep costs, 90 min"]
    T19["T19 the token's life, 30 min"]
    T20["T20 the backup question, 30 min"]
    T21["T21 the mirror's decision record, 60 min"]
    G3{"Owner G3: the mirror's home"}
    T23["T23 the mirror, slice 1, 100 min"]
    T24["T24 the mirror, slice 2, 100 min"]
    T25["T25 the mirror in SystemNix, 100 min"]
    T26["T26 the readers, 100 min"]
    T27["T27 the closing report, 60 min"]
  end
  T16 --> T18
  T05 --> T19
  T16 --> T20
  T21 --> G3
  G3 --> T23
  T23 --> T24
  T24 --> T25
  T25 --> T26
  T26 --> T27
  T17 --> T21
```

## Step 3: the fine breakdown (141 steps, at most 12 minutes each)

Every step names the proof of its own end. A step marked lease commits under the daemon-pause marker with its deadman armed first; a step marked ritual deploys by the rules of [the deploy section of AGENTS.md](../AGENTS.md) (frozen worktree, derivation identity, foreground, wait for `deploy exited`). The work in stargazer-log follows that repository's `AGENTS.md`: `go tool templ generate` after a view, the pinned linter by hand (the dev gate skips it), `buildflow --build-mode dev`.

### Tier 1, the token

| Step   | What                                                                                                                                                                                  | Min | Done when                                                                                          |
| ------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --- | -------------------------------------------------------------------------------------------------- |
| T02.01 | Mint the fine-grained token in the owner's account: repository access to the account's repositories, Metadata read, an expiry of the owner's choice, nothing else                     | 6   | the token's page lists Metadata read and no other permission                                       |
| T02.02 | Open the sops file in the owner's terminal (the runbook's command with `SOPS_AGE_KEY`), replace the placeholder under `github_token`, save                                            | 4   | sops re-encrypts; `git status --short` lists the file as modified                                  |
| T02.03 | Let the daemon commit the file, or commit it under the lease by pathspec                                                                                                              | 2   | `git log -1 --format=%h -- platforms/nixos/secrets/stargazer-log.yaml` is younger than the edit    |
| T03.01 | Reads before anything: `git status --short` (other sessions' paths noted), `git rev-parse HEAD`, the live generation's revision against HEAD                                          | 3   | the three readings on paper                                                                        |
| T03.02 | The pressure: `/proc/pressure/io`, the guard's last trip, `pgrep -af 'bin/deploy'` (no holder), the newest log under `/var/log/systemnix-deploys/` without `deploy exited`            | 3   | no gate refuses; a holder means wait, not fire                                                     |
| T03.03 | A detached worktree at HEAD under `~/.cache/stargazer-token/wt`                                                                                                                       | 2   | the worktree exists; `git -C` prints its HEAD                                                      |
| T03.04 | The identity proof: `nix build --no-link --print-out-paths .#checks.x86_64-linux.stargazer-log` in both trees, outputs to a file                                                      | 10  | equal paths, or the main tree's dirt is named and the deploy waits                                 |
| T03.05 | The evo-x2 toplevel evaluation in the worktree (`nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath`), captured to a file                               | 10  | a derivation path; no `attribute missing`, no `contents have changed`                              |
| T03.06 | The switch: a deploy of any session that started after the secret's commit renders it (the newest log under `/var/log/systemnix-deploys/`); else fire `nix run .#deploy` from the worktree in the foreground                                                | 5   | a deploy is running or its log ends with `deploy exited`          |
| T03.07 | Wait in bounded polls of the newest deploy log for `deploy exited` (a bounded `until` loop per poll, nothing slept in the foreground; 45 to 90 minutes on this box)                   | 12  | the line `deploy exited code=0` and the `PASS:` summary line, both in the log                      |
| T03.08 | The anchor reads: `readlink /nix/var/nix/profiles/system` against `readlink /run/current-system`, the boot entry (`sudo -n sed -n 's/^preferred //p' /boot/loader/loader.conf` names the running system) | 5   | profile, running system and boot entry agree                                                       |
| T04.01 | `systemctl show -p LoadCredential -p ActiveState -p ExecMainStartTimestamp stargazer-log.service`                                                                                     | 2   | active, and `LoadCredential` names `github_token`                                                  |
| T04.02 | `curl -fsS http://127.0.0.1:8131/api/stars` piped to `/run/current-system/sw/bin/jq` (the bare name is crush's builtin in an agent shell) for `owner`, `repoCount`, `starCount`, `fetchedAt`                                                                          | 3   | 200, the owner `LarsArtmann`, both counts above zero                                               |
| T04.03 | The journal since the start, `journalctl -u stargazer-log.service -b --no-pager`, searched for `token` and `rate limit`                                                               | 2   | no line about a missing or placeholder token; no rate-limit line                                   |
| T04.04 | The page through the door: the banner count and the stylesheet's code (`curl -s -o /dev/null -w '%{http_code}'` on `/app.css`)                                                        | 4   | no `sweep failed` in the page; the stylesheet's code on paper (the errata of row 500)              |
| T04.05 | Record the readings (time, counts, the stylesheet's code) in the runbook's live section                                                                                               | 3   | the section names the generation and the counts                                                    |
| T04.06 | The monitor's history of "External HTTPS" around the reset minutes before the token (the probe shares the anonymous budget): a 403 would be the burn's collateral | 3 | the finding on paper; a library row in `docs/todo/monitoring.md` only if there were 403s |
| T05.01 | Edit `modules/nixos/services/stargazer-log.nix`: remove the `knownRed` line of the census check; `nix-instantiate --parse` in the same command                                        | 5   | parsed; `rg -n knownRed` prints nothing for the module                                             |
| T05.02 | Build `.#checks.x86_64-linux.stargazer-log` from a clean worktree of the edit                                                                                                         | 10  | green                                                                                              |
| T05.03 | Commit by pathspec under the lease (deadman armed first)                                                                                                                              | 12  | `git show --stat HEAD` names the module alone                                                      |
| T05.04 | The switch: ride the next deploy of the day, or deploy by the ritual (T03.03 to T03.08)                                                                                               | 12  | the running generation carries the commit (`git merge-base --is-ancestor <commit> <revision>`)     |
| T05.05 | Read the census check: `/api/stars` 200 on three reads five minutes apart; the monitor's journal without a failure line for the check                                                 | 5   | three 200s; `journalctl -u gatus.service --since -20m` names no failure for "stargazer-log census" |
| T05.06 | Close row 1560 (full-line match) in `docs/todo/services.md`, the runbook's token section, a CHANGELOG line; `bash scripts/check-todo-system.sh`                                       | 5   | the row reads `[x]`; the gate's WARN count not higher                                              |

### Tier 2, the census on disk and the loop

| Step   | What                                                                                                                                                                 | Min | Done when                                                                         |
| ------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --- | --------------------------------------------------------------------------------- |
| T06.01 | The decision record under `docs/decisions/`: the state file, the loop, the age contract; the alternatives (sweep on demand as today; SQLite now) and when to reopen  | 12  | the file names decision, alternatives and reopen conditions                       |
| T06.02 | `docs/DOMAIN_LANGUAGE.md`: state, census age, max age, loop                                                                                                          | 5   | the four terms defined and used by the record                                     |
| T06.03 | README: the config rows (`APP_STATE_DIR`, `APP_STARS_MAX_AGE`) and the paragraph on how a sweep runs now                                                             | 5   | both rows in the table                                                            |
| T06.04 | `docs-gates run .`                                                                                                                                                   | 5   | green                                                                             |
| T07.01 | The fixture: one owner, repositories with 3, 150 and 0 stars, one that leaves the list, one that gains a star, one that loses one; stargazer pages with `starred_at` | 8   | the fixture file and its expected request list written down                       |
| T07.02 | The stand-in server in a test helper: the repository list and the stargazer pages, an ETag per page, `If-None-Match` answered with 304                               | 12  | a hand-written request against the server returns the fixture's page              |
| T07.03 | The knobs and the log: hold one request, answer 403 with a rate-limit header, change a star count, the list of every request seen                                    | 8   | each knob proven by one assertion in a scratch test                               |
| T07.04 | One test over today's fetcher through the stand-in: the cold sweep and its request log                                                                               | 6   | the log equals the expected list of T07.01                                        |
| T07.05 | `go test ./internal/stars/ -race -count=1`                                                                                                                           | 3   | rc 0                                                                              |
| T08.01 | The types of the state file: version, owner, `savedAt`, `fetchedAt`, `lastError`, `nextAttemptAt`, repositories with `listed`, stars                                 | 6   | the struct compiles; its comment names every field's reason                       |
| T08.02 | `Save`: a temporary file in the same directory, write, `Sync`, rename, the directory's `Sync`                                                                        | 8   | a test reads the file back after `Save`                                           |
| T08.03 | `Load`: a missing file is an empty state; a newer version is ignored with a log line; a torn file is moved to a `.corrupt-` name and the state is empty              | 8   | three tests                                                                       |
| T08.04 | The two mappings between the census and the state; a repository with `listed` false keeps its events                                                                 | 8   | a mapping test in each direction                                                  |
| T08.05 | The tests of `Save`: a round trip, a torn file, a newer version, a read-only directory (the save fails loudly and the census stays in memory)                        | 12  | four tests green; the log line of the failed save read                            |
| T08.06 | A test that the events of an unlisted repository survive a save and a load                                                                                           | 5   | green                                                                             |
| T08.07 | `go vet ./...` and the suite with `-race`                                                                                                                            | 5   | rc 0                                                                              |
| T08.08 | The package's coverage read (`go test -cover ./internal/stars/`)                                                                                                     | 3   | the number on paper; above the repo's floor                                       |
| T09.01 | The service takes a store (save and load) beside its fetcher                                                                                                         | 3   | the constructor's signature and its callers compile                               |
| T09.02 | Load at construction; the loaded census is the service's when its owner equals the configured owner                                                                  | 6   | a test: the service answers the loaded census before any sweep                    |
| T09.03 | Save after every successful sweep; a failed sweep saves only `lastError` and `nextAttemptAt`, the census untouched                                                   | 8   | two tests: success writes the census; failure leaves the file's census as it was  |
| T09.04 | `Snapshot` returns the census and never sweeps; the TTL now belongs to the loop (T10)                                                                                | 6   | the test that swept on `Snapshot` is rewritten and green                          |
| T09.05 | The restart test: sweep once; a second service over the same directory answers the census; the stand-in's log holds no new request                                   | 8   | zero requests after the second construction                                       |
| T09.06 | The failure test: a sweep that fails keeps the census on disk and in memory                                                                                          | 5   | green                                                                             |
| T09.07 | The composition root: `APP_STATE_DIR`; unset means no persistence (today's behaviour), logged once                                                                   | 8   | the config row, the tag default, the test of the unset case                       |
| T09.08 | The suite, the vet, the README row of `APP_STATE_DIR`                                                                                                                | 6   | rc 0; the row present                                                             |
| T10.01 | The loop: start on a context, sweep at once and then behind a TTL ticker, skip a tick while a sweep runs, end when the context ends                                  | 12  | a test with a fake fetcher: one sweep at start, one per tick, none while one runs |
| T10.02 | The loop in the service's life: started after the listener, stopped in the drain                                                                                     | 8   | the drain test shows the loop's end before the listener's close                   |
| T10.03 | The trigger: `Refresh` asks the loop for one sweep now (coalesced when one runs)                                                                                     | 6   | two calls while one sweep runs produce one more sweep                             |
| T10.04 | `Refresh` waits at most ten seconds: finished is 200 with the census; not finished is 202 with `Retry-After` and the census's `fetchedAt`                            | 8   | two tests                                                                         |
| T10.05 | The route returns the 202 (the `httpx` status shape)                                                                                                                 | 6   | the route test of `POST /api/sweeps` has both legs                                |
| T10.06 | The hang test: the stand-in holds a request; `GET /` and `GET /api/stars` answer under a second with the previous census and its age                                 | 8   | both under a second; the bodies carry the previous census                         |
| T10.07 | The test that `Refresh` during a running sweep answers 202                                                                                                           | 6   | green                                                                             |
| T10.08 | The dashboard's sweep button: on 202 wait `Retry-After`, then read `/api/stars` again (no page reload loop)                                                          | 12  | the page test: one re-read after the wait, no second sweep                        |
| T11.01 | The wire of `/api/stars`: `fetchedAt`, `stale`, `lastError` (a classified family, never the cause) in the body                                                       | 6   | the route's JSON shape test green                                                 |
| T11.02 | The age contract: 200 while the age is within the maximum, else 503 with the same body and `Retry-After`                                                             | 8   | two tests at the edge                                                             |
| T11.03 | `APP_STARS_MAX_AGE` (default 1h) with its three rejections (not a duration; not positive; under three times the TTL, which would flap between two healthy sweeps), the shape `APP_STARS_TTL` uses                                              | 8   | the config tests                                                                  |
| T11.04 | The route tests: fresh; stale; no census yet (503); rate-limited without a token (503, the banner of the anonymous stop)                                                      | 12  | four green                                                                        |
| T11.05 | The page: one banner per state (no token; the anonymous stop (the fleet does not fit the budget); stale with the age; last sweep failed) from a fixture                                  | 12  | four rendered pages in the view tests                                             |
| T11.06 | The age in a header (`X-Census-Age-Seconds`), so the body stays byte-stable between sweeps and the conditional route keeps its ETag                                  | 5   | a conditional request answers 304 between sweeps                                  |
| T11.07 | `go tool templ generate`, `nix run .#css` if the classes moved, `nix build .#checks.<system>.css-drift` (the system of this host)                                    | 6   | the drift check green; no diff under `views/` after a second generate             |
| T11.08 | The suite, the vet, the README rows                                                                                                                                  | 5   | rc 0                                                                              |

### Tier 3, the sweep that asks for what moved, and SystemNix

| Step   | What                                                                                                                                                                                                          | Min | Done when                                                                                         |
| ------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --- | ------------------------------------------------------------------------------------------------- |
| T12.01 | The list read asks for the stable sort (`full_name`) and says so; the stand-in serves the pages in that order                                                                                                 | 6   | the request's query carries the sort; a comment names the reason (a reordering list breaks ETags) |
| T12.02 | The plan of a sweep: the listed counts against the state give the repositories to read                                                                                                                        | 8   | a table test: unchanged, grown, shrunk, new, gone                                                 |
| T12.03 | Read only those, every page of each, four at a time; a complete read replaces the repository's events                                                                                                   | 8   | a test: the read repository's old events are gone from the census                                 |
| T12.04 | A count that fell gets the same full read; an event missing from the read is gone (an unstar, or a renamed account); a read that stopped at the page cap (10 pages, 1,000 stargazers) merges instead, adds and never removes, and marks the repository `truncated`                                                                                           | 5   | the unstar test and the truncated test                                                                                   |
| T12.05 | A repository gone from the list: `listed` false, its events stay, no request                                                                                                                                  | 5   | the test                                                                                          |
| T12.06 | The ETag cache's bound named with its arithmetic (the list pages plus the pages one sweep can read, 512 entries) in the fetcher                                                                               | 6   | the option set; the comment carries the numbers                                                   |
| T12.07 | The tests through the stand-in: a warm sweep asks for the list pages alone; one new star asks for that repository's pages; a rename; an unstar; a repository gone; a repository at the cap                                             | 12  | six request logs equal their expected lists                                                      |
| T12.08 | The README's sentences on what a sweep costs replaced by the stand-in's numbers                                                                                                                               | 6   | no "about a hundred requests" sentence left                                                       |
| T13.01 | After a rate-limit error without a token: the service stores in the state that the fleet does not fit the anonymous budget (`anonymousExhausted`, with the time)                                                                                         | 8   | a unit test on the stored flag; a save and a load keep it                                                                    |
| T13.02 | While the flag is set and no token is exported, the loop sends nothing; a token clears the flag at the next start; `POST /api/sweeps` forces one sweep anyway                                                                                         | 8   | three tests: no request; cleared by a token; one forced request                          |
| T13.03 | The banner says that the fleet does not fit the anonymous budget and names the runbook's token step, instead of the raw error                                                                                                                                                    | 6   | the page test                                                                                     |
| T13.04 | The test with the stand-in's 403: one request, then none, across a second service over the same state                                                                                                                      | 10  | the stand-in's log holds exactly one request                                                             |
| T14.01 | README, FEATURES, STACK (no new dependency), DOMAIN_LANGUAGE: the state file, the loop, the incremental sweep, the back-off                                                                                   | 12  | `docs-gates run .` green                                                                          |
| T14.02 | CHANGELOG under Unreleased; T-23 closed in TODO_LIST                                                                                                                                                          | 6   | the row gone from the open list; the entry dated                                                  |
| T14.03 | `buildflow --build-mode dev` and the pinned `golangci-lint` by hand on the changed packages                                                                                                                   | 12  | the gate's summary green; zero findings                                                           |
| T14.04 | Commit by the repository's policy (the daemon's sweep, or a named commit under a lease)                                                                                                                       | 5   | `git log -1` names the stage's commit                                                             |
| T14.05 | Push on the gate `push`; read CI on that commit on origin                                                                                                                                                     | 5   | `git ls-remote origin refs/heads/master` names it; CI green                                       |
| T15.01 | The module: `StateDirectory = "stargazer-log"`, `APP_STATE_DIR=%S/stargazer-log`, the unit's comment rewritten (one file, the census)                                                                         | 6   | rendered unit carries both lines; the comment no longer says "no state"                           |
| T15.02 | The option `services.stargazer-log.maxAge` (default `1h`) rendered as `APP_STARS_MAX_AGE`, with an eval assertion that it is at least three times `starsTtl`                                                                                                                     | 6   | the option in the unit's environment; a mutant of `20m` fails the evaluation                                                              |
| T15.03 | `nix-instantiate --parse modules/nixos/services/stargazer-log.nix` in the same command as the edit                                                                                                            | 1   | rc 0                                                                                              |
| T15.04 | `tests/test-stargazer-log.nix`: `StateDirectory`, the two environment lines, the option's default and its override                                                                                            | 8   | the check green with the new assertions                                                           |
| T15.05 | The VM test: the directory and its owner; `/api/stars` 503 with a JSON body within 10 s (the 150 s read goes); `GET /` 200 at once                                                                            | 12  | the three legs green; the old long read removed                                                   |
| T15.06 | The census check's `client.timeout` from 45 s to 10 s; a body condition on the owner (row 499's ask)                                                                                                          | 5   | the Gatus syntax leg of the hook green                                                            |
| T15.07 | Build `.#checks.x86_64-linux.stargazer-log` and `.#checks.x86_64-linux.stargazer-log-vm` from a clean worktree of the edit                                                                                    | 12  | both green                                                                                        |
| T15.08 | Commit by pathspec under the lease (deadman armed first)                                                                                                                                                      | 12  | `git show --stat HEAD` names the files of this task alone                                         |
| T16.01 | Reads: the pushed rev on stargazer-log's origin; the lock's current rev of the input                                                                                                                          | 3   | the two revs on paper                                                                             |
| T16.02 | A detached worktree at HEAD; `nix flake update stargazer-log` there, never in the main tree                                                                                                                   | 6   | the worktree's lock names the new rev                                                             |
| T16.03 | `nix flake prefetch --json --refresh` of the input; the `narHash` compared with the lock's                                                                                                                    | 6   | equal                                                                                             |
| T16.04 | `scripts/verify-lock-float.sh` in the worktree                                                                                                                                                                | 5   | rc 0                                                                                              |
| T16.05 | The lock audit and the evo-x2 toplevel evaluation in the worktree, captured to a file                                                                                                                         | 12  | no twin error; a derivation path                                                                  |
| T16.06 | Both files into the main tree in one batch (the audit's paste-ready lines first if a twin appeared)                                                                                                           | 4   | `git diff --stat` names `flake.lock` and `flake.nix` only                                         |
| T16.07 | The §11 preview (`scripts/pre-deploy-check.sh --section-11-only`): every FOD of the closure; a stale shim repaired with `scripts/fod-hash-diff.sh --apply`                                                    | 12  | the PASS line with its realised and verified counts                                               |
| T16.08 | Deploy by the ritual and wait (T03.03 to T03.08); the rollback on paper first: one revert of the lock commit and a switch return to the previous binary, which never reads the state file                                                                                                                                                              | 12  | `deploy exited code=0` with its summary; the anchors agree; the previous lock rev on paper                                        |
| T16.09 | The first-switch reads: the unit's journal names the state path; `/api/stars` answers with a `fetchedAt`; `/app.css` reads 200                                                                                | 12  | the three readings on paper; the stylesheet's 200 closes the errata                               |
| T16.10 | A second switch (the next deploy of anyone) or a restart by the owner: the first `/api/stars` after the start answers 200 with a `fetchedAt` older than the start                                             | 5   | the age read on paper; no GitHub request in the journal before the tick                           |
| T17.01 | The runbook: the sweep row, the token section's next steps, the live section (generation, counts, the state file)                                                                                             | 12  | the three places carry the new truth                                                              |
| T17.02 | The runbook's Ops: the write-timeout trap rewritten (now the loop, a 503 with `Retry-After`); the unstyled-page entry closed with T16.09's read                                                               | 6   | both entries                                                                                      |
| T17.03 | The routing row of `AGENTS.md`; the rows "Census", "Sweep", "State file", "Census age" of `docs/DOMAIN_LANGUAGE.md`                                                                                           | 8   | `bash scripts/check-doc-links.sh` OK                                                              |
| T17.04 | Rows 499 and 500 of `docs/todo/upstream.md` ticked (full-line match) with the evidence revs; the `[decision]` row of the mirror's home in `docs/todo/services.md` re-read, its state sentence brought current | 10  | `bash scripts/check-todo-system.sh` with a WARN count not higher                                  |
| T17.05 | The comment of `modules/nixos/services/sops.nix` (the census answers 503 without a budget, not 401); parsed in the same command                                                                               | 3   | rc 0; the comment read back                                                                       |
| T17.06 | A CHANGELOG line; `dprint check` on every touched file; commit by pathspec under the lease                                                                                                                    | 12  | the hook's walk green; `git show --stat HEAD` names this task's files                             |

### Tier 4, the other 80 percent of the work

| Step   | What                                                                                                                                          | Min | Done when                                                              |
| ------ | --------------------------------------------------------------------------------------------------------------------------------------------- | --- | ---------------------------------------------------------------------- |
| T18.01 | The fetcher counts its requests and cache hits (the kit's ETag statistics, before and after), the sweep's duration and the budget left, into `lastSweep`     | 12  | a test reads the three numbers after a stand-in sweep                  |
| T18.02 | `lastSweep` in the state and on `/api/status`                                                                                                 | 6   | the route's test                                                       |
| T18.03 | SystemNix: the census check's body conditions (the owner; `stale` false)                                                                      | 8   | the check's fixture green; a wrong owner turns it red                  |
| T18.04 | The test that `lastSweep` survives a save and a load                                                                                          | 6   | green                                                                  |
| T18.05 | The runbook's Ops gains the line to read after a deploy                                                                                       | 4   | the line in the runbook                                                |
| T19.01 | The token's expiry date from its page into the runbook's live section                                                                         | 4   | the date in the runbook                                                |
| T19.02 | A `[watch]` row in `docs/todo/services.md` with the date and the rotation steps' pointer                                                      | 5   | the row paired with no queue row (a watch is not harvested)            |
| T19.03 | The rotation steps read once against the launcher's shapes (32 characters alone, no line feed)                                                | 4   | the runbook's steps agree with the launcher                            |
| T20.01 | [The data-ownership page](../agents/data-ownership.md): the state file is derived, one cold sweep rebuilds it, it is in no backup set         | 6   | the entry in the page's table                                          |
| T20.02 | The runbook says so beside the state directory                                                                                                | 4   | the sentence in the runbook                                            |
| T21.01 | The draft in the brainstorm note: the two homes with the reasons against each, the sources and their cycles, the token's move                 | 12  | the note's section "G3" written                                        |
| T21.02 | The first reader named (the stars log) and the second (mr-sync, or the issue row)                                                             | 6   | both named in the draft                                                |
| T21.03 | What the mirror must prove before a reader depends on it: the age contract, a check, a stop that leaves its readers answering stale           | 6   | the three proofs in the draft                                          |
| T21.04 | The owner's question in one paragraph                                                                                                         | 4   | the paragraph asks one thing                                           |
| T22.01 | G3 answered                                                                                                                                   | 0   | the answer is written                                                  |
| T23.01 | The owner creates the public repository from `go-service-template` (or G3 names github-local-sync, made public by the owner)                  | 5   | the repository on origin                                               |
| T23.02 | STACK.md: go-github-kit, go-localsync, the preset, each with its reason                                                                       | 10  | the stack-selection check green                                        |
| T23.03 | The catalog provider: the repositories of each configured owner and organization, items with the raw JSON and `UpdatedAt` from the repository | 12  | the provider compiles against the contract                             |
| T23.04 | The sync through go-localsync's SQLite engine: a full pass, then the incremental pass                                                         | 12  | the store file after each pass                                         |
| T23.05 | A provider test over the stand-in moved into a shared test module                                                                             | 10  | two syncs; the second asks for nothing the first already has           |
| T24.01 | The stars source per repository (the count-diff logic of the stars log, generalized to owners)                                                | 12  | the source's test green                                                |
| T24.02 | The event stream source over `go-localsync/provider/github`                                                                                   | 10  | the source's fixture test                                              |
| T24.03 | The loop on one budget (the kit, with secondary rate limiting on)                                                                             | 8   | the loop's test with a fake source                                     |
| T24.04 | The loopback API (`/api/repos`, `/api/stars`, `/api/events`, `/api/status`) with the age contract on every route                              | 12  | the route tests                                                        |
| T24.05 | The test of a warm cycle's request log                                                                                                        | 10  | the log equals the expected list                                       |
| T25.01 | The port in `lib/ports.nix`, the module (state directory, hardening, the credential)                                                          | 12  | the eval-time audits green                                             |
| T25.02 | The registry row, the Gatus checks (liveness and age), the tile                                                                               | 10  | the registry's assertions green                                        |
| T25.03 | The VM test                                                                                                                                   | 12  | green from a clean worktree                                            |
| T25.04 | The runbook, the vocabulary ("Mirror", "Source"), the routing row of `AGENTS.md`                                                              | 12  | `bash scripts/check-doc-links.sh` OK                                   |
| T25.05 | Deploy by the ritual; the battery's new row                                                                                                   | 12  | the row green after the switch                                         |
| T26.01 | The stars log's second sweeper over the mirror's `/api/stars` (its seam)                                                                      | 12  | the seam's fake replaced by an HTTP fake of the mirror                 |
| T26.02 | The stars log's unit loses the credential when the mirror serves (one line of config)                                                         | 6   | the rendered unit without `LoadCredential`                             |
| T26.03 | mr-sync reads the mirror's catalog (an upstream change in mr-sync); its token file goes                                                       | 12  | mr-sync's unit exports no GitHub token                                 |
| T26.04 | Both reads proven with the mirror stopped: stale, with the age                                                                                | 10  | the two reads on paper                                                 |
| T27.01 | The closing status report: every item of this plan with its state and its row; what stayed open and why                                       | 12  | the report placed; its file name counted before (`wc -c`, at most 255) |
| T27.02 | The plan's rows in both repositories ticked; the brainstorm note's open questions answered or carried                                         | 8   | no open item without a row                                             |

## What this plan must not do (the guards against a well-meant repair)

1. The token's value never lands in a command line, a chat, a file of the tree or a log: the owner pastes it in the sops editor; every verification reads names, shapes and counts.
2. The token of `forgejo-github-sync` is not copied to the stars log: it reads private repositories and eight organizations, more than the stars log may hold.
3. The token must be the owner's own: GitHub's docs say the stargazer listing "will be limited to admins and collaborators", so a token of another account is not an answer.
4. A persisted census never turns the census check green on stale data: the check's meaning stays "GitHub answered within the maximum age", and `/api/stars` answers 503 past it.
5. No sweep waits on a request again: `Snapshot` never sweeps, and `Refresh` waits at most ten seconds.
6. No new dependency in stargazer-log for the state file (the standard library writes it); the vendor hash shim stays as it is, and a stale FOD is repaired with `scripts/fod-hash-diff.sh --apply`, never by a pasted hash.
7. stargazer-log is never pinned (the owner-pin rule): the float runs in a detached worktree with `nix flake update stargazer-log`, never in the main tree.
8. A deploy runs in the foreground, never as a transient unit and never as a background job of the agent shell; its log is read for `deploy exited` before anything is called live.
9. The queue gets no new row from this plan (the intake rule); the one decision row (the mirror's home) sits in the services library since this plan's own commit, and every other task rides rows 499, 500 or 1560.
10. Other sessions' dirty paths are not staged: every commit is by pathspec, under the lease, with the deadman armed before the first write.
11. The mirror (tier 4) is not started before G3, and no agent makes github-local-sync public.
12. The stylesheet rows (row 500, the runbook's entry) close only when `/app.css` reads 200 on evo-x2.
13. The maximum age is never under three times the TTL: a check that goes red between two healthy sweeps pages for nothing.
14. A read that stopped at the page cap never replaces a repository's events: it merges, and the census says `truncated`.
15. The float is undone by one revert of the lock commit and a switch; the older binary never reads the state file, so nothing else needs undoing.

## What the second pass changed

The owner asked for one more improvement before the plan stands. Eight corrections, each from a re-read:

1. T13 could not work as written. An anonymous sweep that waits for the reset spends the refilled budget again at the next reset, so the hourly burn stayed. The sweep now stops for good (a flag in the state, kept across restarts) until a token arrives or a sweep is forced.
2. A repository at the page cap (10 pages, 1,000 stargazers; `fetch.go` lines 21 to 24) was to have its events replaced by a partial read. It is merged now and marked `truncated`.
3. The switch that renders the token is any session's deploy (several a day on this box). T03 and T05 need a deploy of their own only when none comes.
4. The maximum age gets a floor of three TTLs, in the config and as an eval assertion in the module.
5. The rollback of the float is written down.
6. The anonymous callers of evo-x2 were read: nix reads GitHub through its access token; the monitor's probe "External HTTPS" does not, and T04.06 reads its history for the burn's collateral.
7. Two agent-shell traps named in their steps: `jq` by its absolute path (T04.02), the boot entry read in its sudo form (T03.08).
8. A section on how to start, and the ETag statistics named without a guessed identifier (T18.01).

## Step 0 errata (what the planning read corrected)

- The runbook's first table said the anonymous sweep fails with 401. It runs out of the anonymous budget. Corrected in the runbook before this plan was written.
- The comment in `modules/nixos/services/sops.nix` ("which answers 401 to an anonymous client") carries the same error; T17.05 corrects it.
- The stylesheet of the stars page (stargazer-log's row T-24, SystemNix's row 500 and the runbook's live section) is in stargazer-log's tree: `views/stylesheet.go`, `views/static/app.css` and a css-drift check. The rows stay open until a float is live and `/app.css` reads 200 on evo-x2 (T04.04 reads today's binary; T16.09 reads the float).
- The README of stargazer-log says the ETag cache makes repeated requests mostly free. GitHub's page says so for an authenticated request only.
- stargazer-log's row T-23 proposes two ways (answer 503 at once, or sweep in the background). This plan takes the second and adds the state file, because the page then shows a true census during every sweep.
- The first version of the brainstorm note read the stargazer pages "oldest first from the page the stored count ends on". The REST endpoint documents no order, so T12 reads every page of a repository whose count moved. The note is corrected.
- The brainstorm note's first answer on who may list stargazers was superseded the same morning: GitHub's docs carry a note of July 2026 that limits the listing to admins and collaborators.
- HEAD moved from `7a88a20af` (06:05) to `2024f1d6c` (12:02) and generation 1113 replaced an older one while this task ran. Nothing of this task is live: the token is the owner's.

## Harvest

Deliberately not harvested into `TODO_LIST.md`: no new queue row (the intake rule allows three a session and asks for as many closed). The tasks of tiers 1 to 3 are the scope of three existing rows: 1560 of `docs/todo/services.md` (the token, `knownRed`), 499 of `docs/todo/upstream.md` (the sweep off the request path) and 500 (the stylesheet, an errata now). The one `[decision]` row for the mirror's home sits in `docs/todo/services.md` since this plan's own commit (above the token row) and pairs with no queue row; T17 re-reads it. The six items no row names today (the state file, the incremental sweep, the anonymous back-off, the budget read, the token's expiry, the backup decision) are recorded here and join row 499's state sentence when T17 edits it.

## Self-review

- Every open state this plan relies on was read on 2027-01-02: the placeholder in the stars log's token file and the banner's text (the owner's paste at 06:05); `Snapshot` and `Refresh` sweeping on the request path (`internal/api/routes.go`, `internal/stars/service.go`); the ETag cache in memory with 256 entries (go-github-kit at `a393209`); the unit without a state directory and the census check with `knownRed` (`modules/nixos/services/stargazer-log.nix`); rows 499, 500 and 1560 open; stargazer-log's rows T-23 and T-24 open while its tree carries the stylesheet.
- The minutes are estimates from this box's measured work (a docs commit's hook walk about two minutes; a deploy's battery 45 to 60 minutes under load), not measurements of the tasks.
- The shares of the five checks and of the four tiers are my estimate, stated as one.
- Not read for this plan: the launcher's exact journal wording for a missing token (T04.03 searches by the word `token`); the monitor's wording for a failing check (T05.05 reads it); whether a fine-grained token scoped to public repositories passes the admins-and-collaborators restriction (T04 answers it on the first authenticated sweep); the mirror's slices are sized from the stars log's work, not measured.
- This session was cut once for length between its research (11:46) and the writing of this file (12:02). No file had been written before the cut; the tree was re-pinned after it.
- Second pass (13:42 to 13:49): re-read `fetch.go` lines 21 to 24 (the caps), `gatus-config.nix` line 1081 (the anonymous probe of the monitor) and whether nix carries a GitHub access token (it does; the value was not read). Not re-read: whether GitHub counts `/zen` against the anonymous budget (T04.06 reads it from the probe's history).
