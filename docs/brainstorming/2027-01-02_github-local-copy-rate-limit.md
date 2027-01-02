# A local copy of GitHub — raw idea (2027-01-02)

**Owner ask (2027-01-02, beside the stars log's banner):** "look into go-github-kit,
github-local-sync and standard-bug-tracking-schema again to have a local copy of
everything going on on GitHub so we can be more ratelimit efficient".

**What was on screen:** the stars log's sweep had failed with
`rate limit exceeded: reset in 49m19s at 2027-01-02T05:50:31Z, exceeding max wait 15m0s`.

## Why the sweep fails (read on 2027-01-02 between 06:05 and 06:30)

- The secret behind the stars log is still the placeholder, so its launcher exports
  no token and the sweep runs anonymously. Anonymous requests get "60 requests per
  hour", and "Unauthenticated requests are associated with the originating IP
  address" (GitHub's page on REST rate limits): the budget belongs to evo-x2's
  address and is shared by every anonymous caller on the host.
- One cold sweep of the stars log costs the pages of the repository list plus one
  request per hundred stargazers of every repository with a star
  (`internal/stars/fetch.go`: zero-star repositories are skipped, nothing else). A
  fleet past sixty such requests cannot finish inside the anonymous budget.
- The census and the ETag cache of the stars log live in memory only (the unit
  writes nothing), so every restart of the unit pays a cold sweep again.
- A `304 Not Modified` is free only for an authenticated request: "Making a
  conditional request does not count against your primary rate limit if a `304`
  response is returned and the request was made while correctly authorized"
  (GitHub's best practices page). So the anonymous sweep cannot creep forward
  window by window: at each hourly reset it spends up to sixty requests of the
  host's anonymous budget, fails, and leaves none for any other anonymous caller.
- The fix for the page itself is the token ([the stars log's runbook](../services/stargazer-log.md), "The token (owner step)"): 5,000
  requests an hour, counted per token, and its `304`s are free. The local copy
  below does not remove that step; it removes the need for a second and a third
  token, and for a cold sweep at every restart.

## What exists today

| Block                                      | What it is                                                                                                                                                                                                                                                   | State (read 2027-01-02)                                                                                             | Covers                                                                                                                                    | Does not cover                                                                                                                               |
| ------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| go-github-kit (v0.3.3, public)             | The transport kernel under go-github: authentication, a rate-limit gate that waits for the reset up to 15 minutes, retry, an ETag cache, concurrent pagination, a GitHub App authentication package                                                          | Mature; the stars log runs on it                                                                                    | One client's budget, retries, `304`s inside one process                                                                                   | A cache that survives a restart (in memory, 256 entries, oldest evicted first), GraphQL, a "changed since" helper (a roadmap idea)           |
| go-localsync (v0.6.1, public)              | The SDK for "a local-first mirror of any paginated REST API": a provider contract, full and incremental sync, tombstones, change detection, a SQLite event store                                                                                             | Every core row FULLY_FUNCTIONAL                                                                                     | The mirror engine                                                                                                                         | Any provider but GitHub events (`provider/github` v0.2.0); its incremental mode is a creation-time cutoff, which fits streams that only grow |
| github-local-sync (gh-sync, private)       | The application on that SDK: a one-shot sync, a server mode with an interval, an HTMX dashboard, SQLite                                                                                                                                                      | P0 and P1 done; its CI never ran (billing); no release; deployed on no host                                         | One owner's own event stream (stars given, pushes, issues and PRs opened, comments) with full JSON, and the branch lifecycle read from it | The repository catalog, the stargazers of the owner's repositories, notifications, the bodies of issues and PRs                              |
| standard-bug-tracking-schema (proprietary) | The issue schema (bug, user, project, comment) with a GitHub sync engine, an ETag cache with a memory and a bbolt tier, and wire adapters for six trackers (Forgejo among them)                                                                              | Sync engine and adapters FULLY_FUNCTIONAL; "live API clients" of the adapters PLANNED; heavy (web app, billing, AI) | The vocabulary for issues and PRs across trackers; ETags on disk                                                                          | Being a daemon; the Forgejo leg                                                                                                              |
| On evo-x2 today                            | `forgejo-github-sync` (hourly; lists the user and eight organizations on GitHub; reads private repositories, so its token is broader than a public read), `stargazer-log` (anonymous), `mr-sync` (a token file of its own, declared), Forgejo's pull mirrors | Live                                                                                                                | Git, and the repository list read three times by three services                                                                           | Stars, notifications, issues and PRs after a flip                                                                                            |

## What a local copy changes for the budget

Ranked by what each one is worth:

1. **A token.** 60 requests an hour per address become 5,000 per token, and `304`s
   become free. Nothing else works without it.
2. **One budget owner.** Today three services list the same repositories on their
   own, each with a token file of its own or none. A mirror lists once; every
   reader is local and needs no token.
3. **Memory that survives a restart.** A census and its ETags on disk turn every
   restart from a cold sweep into nothing.
4. **Change detection instead of walking again.** The repository list carries each
   repository's star count; only a repository whose count moved needs its
   stargazers read again. One cycle becomes the list pages plus one request per
   changed repository.
5. **Stable page walks.** GitHub: "If you page through a list, use a stable sort
   order", because a reordering list no longer lets updates "reorder the list".
   A list that grows at its end keeps the ETags of its earlier pages; the
   stargazer endpoint promises no order (below), so the stars log must not
   depend on one.
6. **A cache that fits.** The kit's ETag cache holds 256 entries and evicts the
   oldest. A sweep that touches more resources than that, in the same order every
   time, never meets an entry it stored: past 256 pages every request is a `200`
   again, and "mostly `304`s" holds no longer.

## Recommended shape (staged)

**Stage 1, the token (owner, today).** The runbook's steps, with the token minted
on the owner's own account (an admin of the repositories listed; see the access
restriction below). It is the only change that makes the page green, and every
later stage still needs it.

**Stage 2, the stars log keeps its census and sweeps incrementally (the first
slice of the local copy), in its own repository:**

- A state directory with one atomically written state file: the repositories, the
  star events, and for each resource its ETag and the count at the last read.
  That is the data model of the mirror in its smallest form; SQLite comes with
  the second source, through go-localsync's engine.
- The sweep leaves the request path: a loop refreshes on start and then behind
  the TTL, and the page and the census API read the state and say how old it is.
  The page's write timeout against a sweep (a row of the upstream library) goes
  away with it.
- Incremental reads: list the repositories (stable sort, one ETag per page); read
  stargazers only where the star count moved, every page of that repository, so
  the unchanged pages answer `304` wherever the new stars sit; read all pages
  too when the count fell, because GitHub reports an unstar by no other means.
- The ETag cache sized to the fleet (`MaxEntries`), its entries kept in the state
  file so a restart starts warm.
- In SystemNix: a `StateDirectory` for the unit (it writes nothing today), the VM
  test's leg for the state file, the runbook.

Cost after that: a restart reads nothing; an hour costs the list pages plus one
request per repository that gained stars.

**Stage 3, the mirror as its own service, when the second reader exists** (the
queued two-way issue row, mr-sync's portfolio, a GitHub counterpart of the Actions
overview): the mirror package moves into a public service on the fleet's template,
with the token, the sources (catalog, stars, the owner's event stream, later
issues and notifications) and a loopback API; the stars log becomes a reader
through its sweep seam (`stars.sweeper` is an interface its tests already fake);
go-localsync's engine owns the store (tombstones, change detection, SQLite); the
bug-tracking schema names the issues.

**Why not github-local-sync as the home:** it is private, so a SystemNix flake
input cannot fetch it without private-input auth
([docs/agents/go-ecosystem.md](../agents/go-ecosystem.md)), and it carries the v4
CQRS stack with its v5 migration open (its own TODO, GLS-CQRS-V5). Its event
source already lives as the public module `go-localsync/provider/github`, so the
mirror loses nothing by not starting there.

## Gaps and risks to settle first

- **The order of the stargazer pages is not promised.** The REST endpoint
  documents `per_page` and `page` and no sort parameter. Stage 2 therefore reads
  every page of a repository whose count moved and leans on per-page ETags;
  stopping after the page where the known stars end needs GraphQL's `STARRED_AT`
  ordering (an opt-in layer the kit does not carry) or a check that the pages
  read run in one direction.
- **GitHub is restricting who may list stargazers.** Its docs carry the note:
  "In July 2026, to ensure responsible use of this data and to protect users from
  misuse, we are introducing new access restrictions to the endpoints related to
  starring. Access to the stargazers listing endpoints will be limited to admins
  and collaborators." The token must therefore be the owner's own, and an
  organization's repositories answer only where the owner is an admin or a
  collaborator. What an anonymous call answers today was not read here: the live
  sweep dies on the budget before it reaches a stargazer page. This is a second
  reason for the local copy: a history that may not be readable later is kept as
  it happens.
- **Stale by design.** A local copy is as fresh as its loop. The stars log's
  "Sweep again" button asks the loop and the page states the age of the census.
- **Unstars and renames.** A login that was renamed keeps its star under its new
  name; a repository that was renamed keeps its id through the API's redirect.
  Both need a rule before the page shows either as a loss.
- **The secondary limit.** "No more than 900 points per minute" for the REST API,
  one point per GET. A cold fill with four workers runs near it; the kit has
  `WithSecondaryPacing` for exactly that.
- **A larger budget exists if ever needed.** A GitHub App's installation token
  starts at 5,000 requests an hour and gains 50 per repository above twenty, up to
  12,500. The kit's `appauth` package mints those tokens. Not needed for a mirror
  that spends about twenty requests an hour.
- **Small corrections on this side.** The comment in `modules/nixos/services/sops.nix`
  says the census "answers 401 to an anonymous client"; it answers, and runs out
  of budget.

## Open questions for the owner

1. One token for every read-only consumer (the stars log now, the mirror later),
   separate from the token of `forgejo-github-sync`, which reads private
   repositories?
2. Does "everything going on" start with catalog and stars (stage 2), continue
   with the owner's own event stream, and take issues and notifications behind
   the queued two-way row?
3. Is the stars log the right first home of the local copy (recommended), or
   should github-local-sync become public and take it?
4. Until the token exists, should the stars log stop sweeping anonymously? Each
   hour it spends the host's anonymous budget on a sweep it cannot finish.

## Next step when picked up

The token (owner); then stage 2 in the stars log's repository, with a recorded
fixture per source and a test that a second sweep reads only what moved; then the
SystemNix module and its checks; a status report closes each. The two-way issue
sync keeps its own row in [the services library](../todo/services.md) and its
open questions in [the raw idea of 2026-10-16](2026-10-16_two-way-github-forgejo-issue-sync.md).

The Pareto plan of this note, with its 27 tasks, 140 steps, guards and errata:
[the SUPERB plan of 2027-01-02](../planning/2027-01-02_12-02_SUPERB-github-local-copy-the-stars-log-keeps-its-census-sweeps-off-the-request-path-one-github-budget-for-the-host-pareto-plan.md).
