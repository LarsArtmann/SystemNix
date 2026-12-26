# business-networking (`bn`: the birthday-driven networking CLI and its dashboard)

**In tree since 2026-12-25: the CLI on the PATH of every host, the dashboard enabled on evo-x2 behind `bn.<domain>`; live since generation 1091 (switched 2026-12-26 16:27; the unit's first run served both pages, and each Gatus check passed from its first probe).** `business-networking` (github:LarsArtmann/business-networking, private) is a CLI that turns birthdays into a ranked networking plan: it classifies people into their Primal Zodiac signs, ranks them as prospects, finds and enriches candidates, drafts the notes and keeps the outreach log. `bn web` renders its two CSV files (contacts and prospects) as a read-only dashboard. SystemNix adds two things to the repository's own tool: the package on the PATH, and that dashboard as a service.

## How it works

| Unit                                  | What it does                                                                                                                                                                                                                                                                                                                                                                                           |
| ------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `business-networking.service`         | `bn web --addr 127.0.0.1:8129` as the primary user, with the checkout `~/projects/business-networking` as its working directory (`services.business-networking.dataDir`). It reads `contacts.csv` and `prospects.csv` once, at its start; a missing file is an empty table (upstream's first-run form). `Type=simple`, a 256M memory cap, a read-only `/home` and system: the dashboard writes nothing |
| `business-networking-refresh.path`    | Watches both CSV files (`PathModified`) and starts the next unit when either changes                                                                                                                                                                                                                                                                                                                   |
| `business-networking-refresh.service` | A root oneshot: `systemctl try-restart business-networking.service`, which restarts the dashboard only while it runs. One the owner stopped by hand stays off                                                                                                                                                                                                                                          |

**User data, deliberately.** The CSVs are the owner's working files in the checkout, mode 0600, read and written by the CLI in a terminal (`bn ingest`, `bn touch`, `bn merge`). The unit therefore runs as the primary user and reads them where they are: outside every service directory, and in no backup set of this tree ([docs/agents/data-ownership.md](../agents/data-ownership.md); the CLI's own `bn backup` makes its copy).

**Why behind a sign-in.** The dashboard has no sign-in of its own and shows names, employers and wealth of third parties, so it listens on loopback only. Caddy serves it as `bn.<domain>` behind oauth2-proxy: forward-auth for clients outside the LAN, free inside it. That is the posture of [invoices-dashboard](invoices-dashboard.md).

**Freshness.** `bn web` has no reload (upstream reads both files at its start), so the path unit restarts the service when a file changes. The restart takes a moment, far less than one Gatus interval. The durable fix, a reload inside `bn web`, is queued against the repository ([docs/todo/upstream.md](../todo/upstream.md)).

## Integration surfaces

| Surface        | Where                                                                                                                                                                                            | Notes                                                                                                                                       |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------- |
| flake input    | `flake.nix` (`business-networking`, `git+ssh://git@github.com/LarsArtmann/business-networking?ref=refs/heads/master`)                                                                            | master-tracking float, never pinned (owner-pin doctrine): a broken tip is fixed upstream                                                    |
| package        | `inputs.business-networking.packages.<system>.default` (`bn`), on the PATH through `lib/lars-packages.nix`                                                                                       | every host gets the CLI, the Mac included; only evo-x2 serves the dashboard                                                                 |
| module         | `modules/nixos/services/business-networking.nix` (enabled in `configuration.nix`)                                                                                                                | `services.business-networking.{enable,package,port,dataDir,refreshOnChange}`                                                                |
| port           | `lib/ports.nix` (`business-networking` = 8129)                                                                                                                                                   | loopback only                                                                                                                               |
| vHost          | registry entry, `subdomain = "bn"`, `vHost.layer = "protected"`                                                                                                                                  | oauth2-proxy forward-auth outside the LAN                                                                                                   |
| DNS            | `platforms/common/dns-local.nix` (`bn`)                                                                                                                                                          | resolves on evo-x2 and its failover peer                                                                                                    |
| dashboard tile | "bn", group "Career & CRM", `linkedin.png`                                                                                                                                                       | links to `https://bn.<domain>`; bn ships no logo and the icon pack has none for it                                                          |
| Gatus          | "bn dashboard" (`/`, every 60 s) and "bn prospects" (`/prospects`, every 5 min)                                                                                                                  | each page by its title (bn renders the page name, a dash, then `bn`; the patterns stop before the dash): a page that lost its title is down |
| catalog        | `services.catalog.business-networking`                                                                                                                                                           | platform truth (ADR-008)                                                                                                                    |
| guards         | `checks.x86_64-linux.business-networking-units` and `business-networking-cli`                                                                                                                    | the unit contract of the host and the flags of the package                                                                                  |
| tests          | `tests/test-business-networking.nix` (the resolved shape) and `tests/test-business-networking-vm.nix` (one VM: a checkout without `contacts.csv`, the restart on a changed file, a stop by hand) | the VM test is the proof that a missing CSV is not a failed start                                                                           |

## Ops

```bash
# the dashboard and the watch that restarts it
systemctl status business-networking.service business-networking-refresh.path
journalctl -u business-networking.service -n 30 --no-pager
ss -ltnp | grep 8129

# the page, as Gatus reads it (inside the LAN)
curl -fsS https://bn.home.lan/ | grep -o '<title>[^<]*'

# the files the dashboard reads, and what the CLI makes of them
ls -la ~/projects/business-networking/contacts.csv ~/projects/business-networking/prospects.csv
bn stats

# by hand: what the path unit does after a change, and a dashboard left running through the night
sudo systemctl restart business-networking.service
```

- **The page shows an empty table although the file has rows**: `bn web` reads at its start only. Read `systemctl status business-networking-refresh.path` (it must be `waiting`), then the journal of `business-networking-refresh.service`, then restart the dashboard by hand. A page that is stale is the symptom of a path unit that is not running.
- **`prospects.csv not found - showing an empty table`** in the journal: the checkout has no such file (the CLI makes it with `bn find`). The dashboard is right and nothing is broken.
- **`contacts.csv not found - showing an empty table`** in the journal: the checkout has no `contacts.csv` yet (the CLI makes it with `bn ingest`, or with `bn merge` from triaged prospects). The dashboard is right and shows the prospects it has; this was the state on the day it went live (2026-12-26: `prospects.csv`, `pending.csv` and `contacts.example.csv`, no `contacts.csv`).
- **The unit fails at once with `cannot open … file does not exist`**: the command line names a CSV path that does not exist. bn refuses an explicit path that is missing (a flag typo must never read as "no data"); only its bare defaults degrade to an empty table. The unit names no path on purpose. Whoever adds `--contacts` or `--prospects` to `ExecStart` creates the file first.
- **A dashboard stopped by hand stays stopped**: `sudo systemctl stop business-networking.service` is respected by the path unit (`try-restart` restarts a running service only). Start it again by hand.
- **The checkout moved**: `services.business-networking.dataDir` names the directory; the default is `~/projects/business-networking` of the primary user.
- **A file written in several steps restarts the dashboard more than once**: the path unit fires at each change and the page is right once the CLI is done.
- **A broken upstream tip** (owner-pin doctrine: the input is never pinned): fix it in the repository, push, and re-float.
