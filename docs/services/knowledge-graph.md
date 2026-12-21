# knowledge-graph (static web view at knowledge.<domain>)

**Deployed 2026-12-06.** In tree and eval-green since 2026-12-03; the 13
fires of 2026-12-04 were refused by the pressure gates, and the deploy of
2026-12-06 13:28:14 carried it live as generation 1040 (exit 0,
`✓ Boot-entry anchored`). `github:LarsArtmann/knowledge-graph` is a schema.org
JSON-LD knowledge graph of people, organizations and places. This integration
serves two things from ONE flake input:

- the static web view at **https://knowledge.home.lan** (three Observable
  Framework pages over the graph artifact `dotgen` renders), and
- the project's Go CLIs on PATH: `dotgen`, `linklint`, `commandlint` (the three
  binaries the locked package builds; upstream's `search` is built by its own
  devshell only).

There is **no daemon, port, state directory or sync unit**. The site is a Nix
store path (`pkgs/knowledge-graph-site.nix`) that Caddy serves read-only via
`file_server`. Every served byte is reproducible from the commit the
generation names; nothing on disk can drift from the config.

## Integration surfaces

| Surface        | Where                                                                                   | Notes                                                                                                                                                                                                                |
| -------------- | --------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| flake input    | `flake.nix` (`knowledge-graph`, `git+ssh://git@github.com/LarsArtmann/knowledge-graph`) | master-tracking float; non-follower class (own nixpkgs lock)                                                                                                                                                         |
| lock follows   | infra-follows group: `flake-parts` + `treefmt-nix` follow root                          | `nixpkgs` deliberately NOT followed, `lib/lock-audit.nix` `deliberate` row                                                                                                                                           |
| CLIs on PATH   | `lib/lars-packages.nix` (`knowledge-graph = flakePkg inputs.knowledge-graph`)           | `packages.default` is dotgen and also carries `linklint`, `commandlint`                                                                                                                                              |
| site package   | `pkgs/knowledge-graph-site.nix`                                                         | dotgen → `artifacts/knowledge-graph.json` → `bun run build` → `observable/dist`; FOD caches: `bunDeps`, plus `frameworkCache` only while the locked upstream does not declare the page libraries; site built offline |
| service module | `modules/nixos/services/knowledge-graph.nix` (`services.knowledge-graph`)               | enabled in `platforms/nixos/system/configuration.nix`                                                                                                                                                                |
| DNS            | `platforms/common/dns-local.nix` (`knowledge`)                                          | asserted against the registry entry at eval                                                                                                                                                                          |
| vHost          | registry entry, `vHost.layer = "protected"`, `vHost.root = <store path>`                | Layer 2: oauth2-proxy forward-auth for external clients, LAN bypass                                                                                                                                                  |
| dashboard tile | registry `homepage` ("Knowledge Graph", Utilities)                                      | icon is the site's own favicon, shipped through `homepage.iconFile`                                                                                                                                                  |
| Gatus          | registry `checks`: `Knowledge Graph` (5m)                                               | absolute URL, status + `<title>` + response time                                                                                                                                                                     |
| CI auth        | `NIX_DEPLOY_KEYS_BUNDLE_2` needs an `@REPO knowledge-graph` key                         | owner step, see below                                                                                                                                                                                                |

Not present by design: no `lib/ports.nix` entry (no listener), no systemd
unit, no backup (a store path), no OTel (no process), no OIDC client (Layer 2
owns auth), no sops secret.

## Architecture

```
flake input (locked rev)
  ├─ packages.x86_64-linux.dotgen ──► PATH (dotgen, linklint, commandlint)
  └─ src ──► pkgs/knowledge-graph-site.nix
               1. dotgen -format dot             → artifacts/knowledge-graph.json
               2. bun deps FOD  (bunDepsHash)    → node_modules tar, frozen observable/bun.lock
               3a. undeclared upstream only: Framework cache FOD (frameworkCacheHash)
                                                → src/.observablehq/cache tar (ONE networked run)
               3b. declared upstream instead:  empty version directories for
                                                Framework's 15 registry names (no network, no derivation)
               4. bun run build, OFFLINE         → dist/
             = /nix/store/<hash>-knowledge-graph-site
                   └─ Caddy file_server, knowledge.<domain> (Layer 2 protected)
```

Stage 1 is the upstream single-source rule (knowledge-graph ADR-0006): the Go
loader owns the corpus, the web view never parses JSON-LD itself.
Step 2 and, in the undeclared shape, step 3a are fixed-output derivations
because only they touch the network; step 4 runs in the sandbox with no
network and is reproducible (`nix-store --realise --check` on the site drv
exits 0). Which shape applies is read from the locked upstream at eval
(`importsDeclared`: the workspace block of `observable/bun.lock` lists
`@observablehq/plot`, `d3` and `htl`):

- **Undeclared shape** (locked rev `975a8f4`, 2026-12-13). The pages use `d3`,
  `Plot` and `html` without declaring them, so Observable Framework resolves
  those imports and its `npm:htl@latest` import against the npm registry on
  floating ranges (`latest`, or the newest match of a `^` range), outside
  `node_modules`. Letting the site build do that produced four different
  hashes in four builds and failed with `EAI_AGAIN` on this host's resolver
  hiccups, hence the second cache.
- **Declared shape** (from knowledge-graph `57d86f1`, committed 2026-12-12; not
  pushed, so not floated, at the time of writing). The pages import the three
  libraries explicitly and the lockfile pins them, so Framework bundles each
  one from `node_modules` and the site output has no `_npm` directory. Only
  Framework's own client bundle still asks the registry for `latest` of 15
  optional libraries these pages never load; an empty version directory per
  name answers that from the cache. The site derivation seeds them
  (`frameworkRegistryLibraries`: the version `node_modules` holds for a
  library it contains, otherwise the one pinned in the builder) and fails if
  `dist/_npm` exists. One fixed-output derivation is left (`bunDeps`). The
  undeclared shape is untouched by this branch: its site derivation has the
  same store path as before the branch existed.

## Ops

- **URL**: LAN/VPN **https://knowledge.home.lan** (LAN bypasses forward-auth;
  external clients authenticate through Pocket ID).
- **Sensitivity**: the graph carries family birth dates and addresses. It sits
  behind the same Layer 2 as every other private `home.lan` surface. Do not
  move the entry to `vHost.layer = "plain"`, and do not publish it outside the
  LAN; upstream's own public-view decision (knowledge-graph TODO-046 D1) is
  still open.
- **CLIs**: `dotgen` must run FROM a corpus checkout root (it scans
  CWD-relative `Person/`, `Organization/`, … and rejects an empty graph).
  `search` (the offline semantic search over a built index) is not on PATH:
  the package builds three binaries. See the upstream `AGENTS.md`.

## Updating content

The served site is built from the **locked git rev**, so it is stale by design
between floats. To publish corpus or page changes:

```bash
# in the knowledge-graph checkout: commit + push to origin/master
cd /home/lars/projects/SystemNix
nix flake update knowledge-graph        # targeted float; NEVER a bare `nix flake lock`
nix run .#deploy
```

Then verify (see Deploy). A float that lands on a rev whose go.sum moved can
re-stale the dotgen vendorHash under its own pins; that is the
vendorHash-drift class below.

## Deploy

1. Targeted float only (command above). Confirm the lock moved by reading the
   rev, never by the command's exit code:
   `python3 -c "import json;print(json.load(open('flake.lock'))['nodes']['knowledge-graph']['locked']['rev'])"`
2. `nix run .#deploy` in a quiescent window (house deploy discipline).
3. Post-deploy:
   - `readlink /run/current-system` equals the newest `system-N-link`.
   - `curl -s https://knowledge.home.lan/ | grep -c '<title>Knowledge Graph</title>'`
     prints `1` (from the LAN; external goes through the SSO redirect).
   - Gatus shows `Knowledge Graph` green.
   - `dotgen -h` resolves on PATH in a NEW shell.
   - The deploy log carries `✓ Boot-entry anchored` (a switch that reported
     exit code 4 without that line reverts at the next reboot, see AGENTS.md).

Two of those legs need a reading a session without root or a Gatus login
can make (used 2026-12-12 against generation 1044):

- **Boot entry:** the entry files and `loader.conf` are root-only, but
  `/sys/firmware/efi/efivars/LoaderEntrySelected-*` is world-readable. Skip
  its first 4 bytes; the UTF-16 value names the entry that booted, and the
  running system is the one that entry loaded (`init=` in `/proc/cmdline`).
- **Gatus:** the API and badges answer 401 to every unauthenticated reader
  (the UI signs in through Pocket ID). Read the check as the alert relay's
  journal, which names every trigger and resolve it forwards or suppresses
  (`journalctl -u gatus-alert-relay --since "$(systemctl show gatus -p
  ActiveEnterTimestamp --value)"`): no line naming the endpoint means no
  alert in that window. Then reproduce the check's conditions from the host
  on the same URL: `curl -s -o /dev/null -w '%{http_code} %{time_total}\n'
  https://knowledge.home.lan/` plus the title count above.

**Reading a `Knowledge Graph` page (2026-12-18):** the check needs the chain
in front of the site (dnsblockd answers the name, Caddy serves it), so it
pages while the site itself is fine. The Gatus journal kept since 2026-12-11
14:41 holds two triggers and nothing else:

- 2026-12-16 20:56:42: dnsblockd was stopped at 20:50:03 and came back at
  21:14:02 after two refused starts. The name is not in `/etc/hosts`, and
  the host's second nameserver (9.9.9.9) answers NXDOMAIN for it, so the
  check could not resolve its URL while dnsblockd was down. 61 checks paged
  between 20:50 and 21:16, and the relay forwarded 58 reports that the
  incident API accepted between 20:50 and 21:40 (56 triggers for 48 distinct
  checks, 2 replays). Resolved at 21:23:19.
- 2026-12-15 16:48:52, in the memory and IO storm of that afternoon, beside
  the memory pressure, `Overview vHost`, `systemd-graph` and
  `systemd-timer-monitor` pages. The relay's report of it was refused with
  429, so no task was minted.

The alert text names these causes since 2026-12-18 (in tree, live with the
next deploy). Two reads separate them: `getent hosts knowledge.home.lan`
(no answer: DNS, read `journalctl -u dnsblockd`), then the curl above (200:
the site is up and the page was a transient; anything else: Caddy, the
site's store path, or a storm still running, read `journalctl -u caddy`).
Which condition failed on each tick was not read: the Gatus result store is
root-only. Evidence:
`docs/status/tasks/2026-12-18_14-25_task-000001a2806f544f50bf4ce4b40f00000000.md`.

**The name is pinned in `/etc/hosts` since 2026-12-22 (in tree, live with the
next deploy):** the same chain paged a second time on 2026-12-21. dnsblockd
was stopped at 11:07:05 by a hand restart (`systemctl restart dnsblockd`,
run without a terminal from this repository's directory, 13 seconds after the
same user changed the owner and the mode of its database files), its start
refused at 11:17:19 after ten minutes in the memory guard's zone-6 storm of
that morning, stopped again at 11:19:05 and `Started` at 11:26:23. The check
paged at 11:20:13; 20 endpoints triggered between 11:00 and 11:40, among them
`Overview vHost` and the DNS family. `Architecture Catalog`, the same check
shape with its name in `/etc/hosts`, paged in neither outage. The module now
pins `knowledge.<domain>` in `/etc/hosts` (`networking.hosts`, at
`networking.local.lanIP`, beside the two pins of
`platforms/nixos/system/networking.nix`): nsswitch reads `files` before `dns`,
so the check resolves through a dnsblockd restart and keeps what is left of
its chain, the dnsblockd-CA certificate, Caddy and the site's store path; the
resolver keeps its own checks. What still pages: a storm that makes the page
slower than 2 s, Caddy or the store path, and a stale pin if the LAN address
of the host moves without `networking.local.lanIP` following. Until the deploy
lands, read the page as on 2026-12-18. Evidence:
`docs/status/tasks/2026-12-22_00-08_task-000001a2981f1f3c6bbc03675bed00000000.md`.

## Tests

Three checks own this module (`tests/default.nix`), all under `nix flake check`:

```bash
nix build .#checks.x86_64-linux.knowledge-graph --no-link -L # eval only, seconds
nix build .#checks.x86_64-linux.knowledge-graph-dotgen --no-link -L # realises dotgen, seconds warm
nix build .#checks.x86_64-linux.knowledge-graph-vm --no-link -L # boots a VM, ~25 s warm
```

- **`knowledge-graph`** (`tests/test-knowledge-graph.nix`) resolves two
  minimal hosts, one with the service enabled and one without, and asserts
  19 cases on the difference: exactly one registry entry (`subdomain
  "knowledge"`, Layer 2 `protected`, the site package as a static root, no
  port); no unit, timer, path, socket, slice or mount; a Caddy vHost that is
  a `file_server` over the package root behind the forward-auth / LAN-bypass
  split, with no `reverse_proxy`; exactly one Gatus check `Knowledge Graph`
  on the absolute URL every 5m with the three conditions, its group, its
  alert and the name pinned in `/etc/hosts` at the LAN address (no pin with
  the service disabled, and none on a host whose `networking.local` declares
  no `lanIP`, the shape of the VM test); one dashboard tile whose icon-pack
  file exists in the locked input;
  the catalog row; and the default package, which is `knowledge-graph-site`
  built from the locked input with the input's own `dotgen`, in the shape the
  locked upstream dictates (`frameworkCache` offered exactly while upstream
  does not declare the page libraries, the seeded library list exactly while
  it does). One negative leg moves the entry to an unregistered subdomain and
  requires the registry's DNS-consistency assertion to fail eval.
- **`knowledge-graph-dotgen`** (`tests/default.nix`) realises the locked
  input's `dotgen` and the three CLIs through the input's own pins (its
  go-modules vendorHash and toolchain) and runs `dotgen -h`. A float that
  re-stales the vendorHash therefore fails `nix flake check` here instead of
  the deploy.
- **`knowledge-graph-vm`** (`tests/test-knowledge-graph-vm.nix`) boots the
  real caddy module on the dnsblockd-CA mint path: no unit of any kind
  carries the service's name; a LAN client (loopback, and an address inside
  the LAN subnet) gets the index with the title marker; a nested page, a
  directory index and a data file serve; a missing path answers 404 with
  the branded not-found page and never the site's own index (the same page
  answers on both catch-alls and on the cloud mirror, because the edge's
  error route belongs to the whole listener); an external client is sent to
  sign in (302) while the gateway is up and gets an error status, never the
  marker, once the gateway is stopped; LAN still gets 200 with the gateway
  down; the cloud-zone mirror serves the same root. The test also logs,
  without asserting it, which headers the 404 and the gateway-down answer
  carry (none of the edge's security headers; see Gotchas).

Not covered, by design: the served root is a fixture with the real site's
shape (the site build needs its networked cache FODs and is the package's own
concern), and the gateway is a stand-in that answers 401 on `/oauth2/auth`
(an authenticated external client is never exercised).

Both checks were shown to fail (2026-12-12, two mutations of the module in
a detached worktree): with `vHost.layer = "plain"` the eval check fails
`layer-protected` and `caddy-file-server-with-auth-split` and the VM test
fails at the external-client leg (200 instead of 302); with the root
pointed at another package the eval check fails `static-root-no-port` and
`caddy-file-server-with-auth-split` and the VM test fails at the first LAN
leg (404).

The missing-path leg was shown red on 2026-12-20, on the caddy module
before its catch-alls' 404 handler declared a root (the state this site
answered with live until then): the test stopped at `a missing path lacks
the branded not-found page`, with the site's index in the message.

## vendorHash drift class

NON-FOLLOWER on nixpkgs, so a root nixpkgs bump cannot re-hash the dotgen
go-modules FOD. It re-stales in two cases: (a) the input floats to a rev whose
`go.sum` moved, (b) upstream's own nixpkgs pin moves. Fix upstream (bake the
true hash, push) rather than adding a consumer-side shim in
`lib/lars-packages.nix`; a shim is the last resort and follows the house
nix-hash-fix evidence rule.

Two more fixed-output hashes live in `pkgs/knowledge-graph-site.nix`, both
refreshed via the got-hash loop (placeholder → read `got:` → paste):

- `bunDepsHash`: keyed by SystemNix's `pkgs.bun` AND upstream's
  `observable/bun.lock`. A bun bump or a lockfile float changes it.
- `frameworkCacheHash` (undeclared shape only): keyed by the set of imports
  the pages use and the registry's answers for their (floating) ranges. A new
  release of a resolved package (`htl`, `d3`, ...) or a new import upstream
  changes it. A new import that the cached run never resolved makes the
  OFFLINE site build fail with `fetch failed`; that is the loud signal to
  refresh it.

The declared shape has one hash. When the lock floats past knowledge-graph
`57d86f1` the builder drops `frameworkCache` and `frameworkCacheHash` by
itself and only `bunDepsHash` needs the loop (that commit changes
`observable/bun.lock`, so the current value mismatches; the got value for
`57d86f1` against the `bun` of the 2026-12-13 lock was
`sha256-tiMeh8iN7c31Q2wo/vda1s8wS62yN5ydI4tyBXqx+OU=`, a hint, never a paste:
a bun bump moves it). The versions pinned in `frameworkRegistryVersions` only
name the seed directories of libraries the pages never load, so a newer
registry release cannot change the site. A Framework release that resolves a
further name fails the site build offline with `fetch failed` at
`bundle /_observablehq/client.js`: add the name. Delete the undeclared-shape
branch once the lock has floated.

Refresh both caches' hashes first-hand before pasting: run
`nix-build` on the package with placeholders and read the `got:` lines.
Never hand-edit a hash.

## CI auth (owner step)

The input is a private repo fetched over `git+ssh`. Local deploys use the
owner's ssh agent. CI needs a read-only deploy key appended to
`NIX_DEPLOY_KEYS_BUNDLE_2` under an `@REPO knowledge-graph` header
(`docs/agents/go-ecosystem.md` "Bundle recipe"). Until that lands, CI jobs that
evaluate the flake fail on the fetch; local evals and deploys are unaffected.

## Gotchas

- **A green `observable build` is not a rendered page** (upstream
  WP-22): a Framework `js` block that fails to compile is baked into the page
  as an inline error cell with exit 0. The Gatus check pins the `<title>` of
  the built index; after touching upstream pages, also grep the built store
  path for `SyntaxError`.
- **The site build must stay offline**: if `bun run build` in the site
  stage ever reaches for the registry, a cache is stale or a hash was
  pasted wrong; fix the cache, do not add network to the site stage.
- **A cold declared-shape build needs the seed directories**: without them
  Framework's client bundle fails offline at `bundle /_observablehq/client.js
  → npm:react-dom@latest → [TypeError: fetch failed]` although every page
  import resolves from `node_modules` (measured 2026-12-12).
- **`dotgen` refuses an empty graph**: a source that loses its corpus
  directories fails the site build instead of shipping an empty site. That is
  the intended guard; do not add `-allow-empty`.
- **No freshness metric**: unlike architecture-catalog there is no sync unit
  to go stale silently; staleness equals the lock rev and is visible in
  `flake.lock`.
- **A missing path answered 404 with the site's own index page until
  2026-12-20** (the status was right; the body was the index). The cause sat
  in the edge, not here: `handle_errors` routes belong to the whole `:443`
  server, and the two catch-all vHosts' 404 handler (`rewrite *
  /index.html` + `file_server`, no `root` inside the block) ran for every
  site without its own handler, with the erroring site's root. Fixed in
  `modules/nixos/services/caddy.nix`: the 404 handler is one helper,
  `notFoundRoute`, with its root inside the block, so this site answers the
  1633-byte branded page (`docs/services/caddy.md`, "The handler's root is
  its own"); in tree since 2026-12-20 and live from the next deploy. Still
  true after the fix: the page carries none of the vHost's security headers,
  because an error route runs outside the site's directive chain; that is
  the row "Branded error pages answer without the edge's security headers"
  in `docs/todo/services.md`.

## Related

- `docs/services/architecture-catalog.md`: the other static Layer 2 vHost
  (timer-synced state dir instead of a store path).
- `docs/agents/integration-registry.md`: registry conventions.
- Upstream: `docs/adr/0006-single-source-graph-data.md` in knowledge-graph.
