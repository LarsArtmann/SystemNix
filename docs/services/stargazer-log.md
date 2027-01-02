# stargazer-log (the GitHub stars log of the fleet's public repositories)

**In tree since 2026-12-30, live on evo-x2 since 2026-12-31 (the unit's first start 06:56 CET; generation 1102 of 08:30 carries its final shape): behind `stargazer-log.<domain>`, with a liveness check, a census check and a dashboard tile ([what is live](#live-on-evo-x2-read-2026-12-31)). The census check is KNOWN-RED by design until the owner sets the GitHub token (it pages nobody until then): [The token](#the-token-owner-step).** `stargazer-log` (github:LarsArtmann/stargazer-log, public) is a small dashboard that answers one question about the `LarsArtmann` account: who starred what, and when. It sweeps the GitHub API once, keeps the census, and renders the newest star events in one feed, the per-repository rollup beside GitHub's own counts, and the totals. SystemNix adds three things to the repository's own tool: the unit, the token, and the vHost.

## How it works

| Part                     | What it does                                                                                                                                                                                                                                                                                                                            |
| ------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `stargazer-log.service`  | `stargazer-log serve` behind the token launcher, as `Type=notify` with `WatchdogSec=30s` (the app sends `READY=1` and `WATCHDOG=1`), a dynamic user with no directory, a read-only system, an inaccessible home and a 256M memory cap. It writes nothing: the census lives in memory and is swept again                                 |
| the launcher             | A `writeShellApplication` in front of the binary: it reads the credential `github_token`, trims it, and exports it as `GITHUB_TOKEN` only when it is shaped like a token (`github_pat_…`, `ghp_…`, `gho_…`). The placeholder exports nothing and the journal says why in one line                                                       |
| the sweep                | The first page render and every render after `APP_STARS_TTL` (10 minutes) sweep GitHub: about a hundred requests for a hundred-repo fleet, then the census is served behind its TTL. Without a token the sweep runs out of budget; the census answers 503; the page still renders, with a banner that says what the missing token costs |
| `stargazer-log.<domain>` | The registry's protected vHost: forward-auth for clients outside the LAN, free inside it. The page has no sign-in of its own, and `POST /api/sweeps` forces a sweep, so the door is the LAN's                                                                                                                                           |

**Why loopback and a sign-in.** The dashboard shows the stargazers of public repositories (public data), but it also takes a command (`/api/sweeps`) that spends the token's API budget, and its health page (`/health`) loads a script from a CDN. It listens on `127.0.0.1:8131` only; Caddy serves it as `stargazer-log.<domain>` behind oauth2-proxy, the posture of [business-networking](business-networking.md).

**Why the token is a credential.** The sops secret is root-owned (`sops.secrets.stargazer_log_github_token`, from `platforms/nixos/secrets/stargazer-log.yaml`) and PID 1 hands it to the unit as `LoadCredential=github_token`: the unit never reads under `/etc` or `/home` (the [television hook](lg-tv.md) lesson). With `services.stargazer-log.tokenFile = null` the unit starts with no credential at all.

**Two checks, not one.** Liveness (`/healthz`, every 60 s) never touches the sweep: it answers from the process alone, in milliseconds. The census (`/api/stars`, every 5 minutes) answers 200 only behind a sweep that succeeded, so it is the one line that turns red when the token is missing, expired or wrong. A check of the page was rejected on purpose: a fast failed sweep renders the page with its banner (200), a slow one ends in a 500 or an empty reply, so the page is not a signal. The tile's `checkUrl` is the liveness path for the same reason (the probe of a tile runs every 30 seconds; a page probe would sweep GitHub sixty times an hour or wait on a sweep). The census check is `knownRed` while the secret is the placeholder: its Gatus name ends in `(KNOWN-RED: …)`, it carries the tag `known-red`, and it pages nobody, because a check that fails on purpose is not an outage ([the registry's rule](../agents/integration-registry.md)). The day it first reads green that reason is stale, and the token step below ends with dropping it.

## Integration surfaces

| Surface        | Where                                                                                                                                                                                                                                                                   | Notes                                                                                                                                                                            |
| -------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| flake input    | `flake.nix` (`stargazer-log`, `github:LarsArtmann/stargazer-log?ref=refs/heads/master`)                                                                                                                                                                                 | master-tracking float, never pinned (owner-pin doctrine): a broken tip is fixed upstream. Three identity follows (nixpkgs, go-nix-helpers, flake-parts) keep one node per source |
| package        | `inputs.stargazer-log.packages.<system>.default` (`bin/stargazer-log`, `brandAssets`)                                                                                                                                                                                   | evo-x2 alone enables it; no other host has the package on its PATH                                                                                                               |
| module         | `modules/nixos/services/stargazer-log.nix` (enabled in `configuration.nix`)                                                                                                                                                                                             | `services.stargazer-log.{enable,package,port,tokenFile,starsTtl}`                                                                                                                |
| port           | `lib/ports.nix` (`stargazer-log` = 8131)                                                                                                                                                                                                                                | loopback only; upstream's `:8080` is not this host's block                                                                                                                       |
| vHost          | registry entry, `subdomain = "stargazer-log"`, `vHost.layer = "protected"`                                                                                                                                                                                              | oauth2-proxy forward-auth outside the LAN                                                                                                                                        |
| DNS            | `platforms/common/dns-local.nix` (`stargazer-log`)                                                                                                                                                                                                                      | resolves on evo-x2 and its failover peer                                                                                                                                         |
| dashboard tile | "stargazer-log", group "Development", `stargazer-log.svg`                                                                                                                                                                                                               | the package's own mark (`brandAssets/mark.svg`) rides into the icon pack; the dot probes `/healthz`                                                                              |
| Gatus          | "stargazer-log" (`/healthz`, every 60 s) and "stargazer-log census" (`/api/stars`, every 5 min)                                                                                                                                                                         | liveness by the go-health pass document; the census by `200` and the owner in the body; `client.timeout` 45 s for the census                                                     |
| health hub     | a remote line in `services.health-dashboard.remotes` (`/health`)                                                                                                                                                                                                        | the go-health page of the app; without the line the nightly rediscover fails on a live endpoint                                                                                  |
| secret         | `platforms/nixos/secrets/stargazer-log.yaml`, key `github_token`                                                                                                                                                                                                        | a `PLACEHOLDER` until the owner mints the token; declared in `modules/nixos/services/sops.nix` with `restartUnits = [ "stargazer-log.service" ]`                                 |
| catalog        | `services.catalog.stargazer-log`                                                                                                                                                                                                                                        | platform truth (ADR-008)                                                                                                                                                         |
| tests          | `tests/test-stargazer-log.nix` (the resolved shape, and the launcher run with four credential files), `tests/test-stargazer-log-vm.nix` (one VM: the notify start, the credential path, a stop), `stargazer-log-bin` (the locked package builds and prints its version) | the VM test is the proof that the unit starts under its real sandbox; the census behind an accepted token is proven on the host only                                             |

## The token (owner step)

The service runs without a token and says so; the census needs one. A fine-grained PAT with read-only access to public repositories is enough (a classic `ghp_` token works too); it raises the API budget from 60 to 5,000 requests an hour, and the ETag cache keeps a re-sweep mostly at 304s, which cost nothing.

```bash
# in a terminal of the owner (the value never lands on a command line):
# replace PLACEHOLDER under github_token, save, close
cd ~/projects/SystemNix
SOPS_AGE_KEY=$(sudo cat /etc/ssh/ssh_host_ed25519_key | ssh-to-age -private-key) \
  sops platforms/nixos/secrets/stargazer-log.yaml

# the rendered secret changes at the next activation, and the switch
# restarts the unit on it (restartUnits)
nix run .#deploy

# then the census reads 200, and the check turns green within two probes
curl -fsS http://127.0.0.1:8131/api/stars | jq '{owner, repoCount, starCount, fetchedAt}'

# a green KNOWN-RED check is a stale one: remove the knownRed line of the
# census check in modules/nixos/services/stargazer-log.nix, then deploy once
# more, so the check pages again from then on
```

A rotation is the same steps without the last one. A token that was revoked reads like a missing one: the census check red, `401` in the journal, the page with its banner.

## Live on evo-x2 (read 2026-12-31)

The unit's first start was 2026-12-31 06:56 CET, carried by another session's deploy (the service's commits were in the tree since the evening before). That first system was built from an older tree: it carried the launcher's first wording and the census check with its Discord alert, which paged once (07:14:49) before the switch of 08:01 replaced it. Generation 1102 (written 08:30, the tree at `599550530`) is the first profile generation with the final shape: the known-red census check and the launcher's wording. The live unit's command line equals the one the tree builds (read at 13:10: the launcher and the package, by store path).

| Read on 2026-12-31 (the hour of each read) | Value                                                                                                                                                                                                                                                                               |
| ------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| unit, watchdog, memory (18:17)             | active since 08:01:33 (one restart by a switch at 08:01: a 5 s drain, a clean stop), no crash restarts; the watchdog stamp 3 s old under a 30 s `WatchdogSec`; 20 MB resident, 34 MB at its peak, under the 256M cap                                                                |
| loopback (09:50)                           | `/healthz`, `/readyz`, `/startupz`, `/version`, `/api/status` and `/health` 200; a missing path 404                                                                                                                                                                                 |
| the page (18:20)                           | `/` 200 with its banner, and unstyled: the frame's one stylesheet `/app.css` answers 404, because the application ships none (the upstream row below); the icons and the manifest answer 200                                                                                        |
| census (18:17)                             | `/api/stars` 503 to the Gatus probe (136 probes in 11.3 hours, one per 5 minutes): the anonymous sweep fails, which is the known-red state                                                                                                                                          |
| the door (09:50)                           | `https://stargazer-log.<domain>` 200 from the LAN through Caddy with HSTS and nosniff; the post-deploy battery's auth-gateway leg reads `stargazer-log.home.lan → 200`                                                                                                              |
| the name, the tile (09:50)                 | resolves to the host's LAN address; group Development in the rendered `services.json`, its mark in the icon pack                                                                                                                                                                    |
| Gatus (the whole boot, 18:17)              | the census check in the live configuration under its KNOWN-RED name, with the tag `known-red`, no Discord alert and the dashboard's ingest alert alone; the gatus journal of the boot holds one Discord page for it (07:14:49, the first system) and no line for the liveness check |

The checks of the tree at `0474a4b52` (a clean worktree): `stargazer-log`, `stargazer-log-bin`, `stargazer-log-vm`, `features-drift` and `registry-matrix-drift` green.

**The page is unstyled (2026-12-31, open upstream).** The frame the app shell renders links one stylesheet, `/app.css`, and nothing serves it: the repository has no `css/app.css` entry and no Tailwind build, and its `.buildflow.yml` skips `tc-css-check` on a premise the shell's README contradicts ("it delivers no CSS at all"). The page carries its data and its Tailwind classes; the classes have no rules behind them. The row is stargazer-log's T-24 and [the upstream library](../todo/upstream.md); once the locked revision serves the stylesheet, the VM test gains the leg `/app.css` 200.

## Ops

```bash
# the unit: active (running) once READY=1 arrived; the watchdog stamp moves
systemctl status stargazer-log.service
journalctl -u stargazer-log.service -n 30 --no-pager
ss -ltnp | grep 8131

# the documents, as Gatus reads them
curl -fsS http://127.0.0.1:8131/healthz
curl -fsS http://127.0.0.1:8131/version

# the census, and a sweep by hand (the button "Sweep again" does the same)
curl -fsS http://127.0.0.1:8131/api/stars | jq '.repos | length'
curl -fsS -X POST -d '{}' http://127.0.0.1:8131/api/sweeps | jq '{fetchedAt, starCount}'

# the page, inside the LAN
curl -fsS https://stargazer-log.home.lan/ | grep -o '<title>[^<]*'

# what the unit was handed (names and types, never values)
systemctl show -p LoadCredential -p WatchdogUSec -p MemoryMax -p DynamicUser stargazer-log.service
```

- **`stargazer-log: the token file holds no GitHub token` in the journal, and the census check red (KNOWN-RED, so nobody is paged)**: the secret is still the placeholder (or empty). Nothing is broken; [set the token](#the-token-owner-step).
- **`fetch stars: … 401` in the journal**: the token is wrong, expired or revoked. Set a new one the same way.
- **`rate limit exceeded: reset in … exceeding max wait 15m0s` in the banner or the journal**: the anonymous budget of the host's address, 60 requests an hour, shared by every anonymous caller of evo-x2. A cold sweep of this fleet does not fit into it, and a `304` is free only for an authenticated request, so at each hourly reset the unit spends the budget again on a sweep it cannot finish and leaves none for another anonymous caller. [Set the token](#the-token-owner-step). The token must be the owner's own: GitHub's docs say the stargazer listing is limited to admins and collaborators of a repository.
- **The census check red while liveness is green**: that pair is the design. Liveness says the process answers; the census says GitHub answered. Read the journal for the sweep's own error before touching the unit.
- **`GET /` answers 500 after 30 seconds, or an empty reply**: a sweep is hanging (a rate-limited IP waits for the window to reset, bounded by the app's three-minute budget) and the server's write timeout ends the response first. `/healthz` stays green throughout. The sweep sits on the request path of the page and the census API (the service's mutex is held while it runs), so a hanging GitHub slows exactly those two paths. Restart the unit to drop a stuck sweep; the rate limit lifts on its own.
- **A sweep that outlasts 30 seconds behind a valid token** (a large fleet, a cold cache) would meet the same write timeout on the page: an upstream question (the server's write timeout against a sweep on the request path), queued against the repository ([docs/todo/upstream.md](../todo/upstream.md)).
- **The page renders without its styles**: expected until upstream ships the stylesheet (`/app.css` answers 404; see the live section). Nothing on this side serves a stylesheet in the app's place: the fix is the application's.
- **`GET /health` every second and a half in the journal**: an open page of the health hub, which fetches every remote fresh on each of its own reads (its design, [health-dashboard](health-dashboard.md)). Nothing to fix on this side: the render takes about a hundred microseconds and never touches the sweep (12,350 reads in 6.3 hours on the first day).
- **`status=500` in the access log for `/api/stars` during a deploy**: the unit restarted and the first request swept; it answers 200 on the next request once the census is in memory.
- **A broken upstream tip** (owner-pin doctrine: the input is never pinned): fix it in the repository, push, and re-float.
- **The launcher's shapes are a guard, not a validator**: any `github_pat_…`, `ghp_…` or `gho_…` value is handed to GitHub as it is; GitHub says whether it is valid (401).
