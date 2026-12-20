# paperless-facts (invoice and receipt facts over the Paperless corpus)

**Live on evo-x2 since 2026-12-20: the three units since generation 1075 (03:23), the vHost since 15:25, the hourly sync since generation 1076 (19:12), behind `paperless-facts.home.lan`.** `paperless-facts` (github:LarsArtmann/paperless-facts, private) answers the seven accounting questions for every document of the Paperless-ngx corpus, invoices and receipts first: who the document is for, who issued it, the tax IDs, the dates, the amounts. It reads a local copy of the corpus, stores one row per document in a ledger, and serves the rows over a loopback HTTP API. **Nothing is written back to Paperless**: the API token only reads.

## How it works

| Unit                            | What it does                                                                                                                                                                                                    |
| ------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `paperless-facts.service`       | The API (`127.0.0.1:8124`, `Type=notify`). Every request opens `ledger.jsonl` itself, so a sweep needs no restart. Routes: `/healthz`, `/api/status`, `/api/documents/{id}/facts`, `/api/census`, `/api/review` |
| `paperless-facts-token.service` | Mints a Paperless API token at run time (`drf_create_token` as the paperless user, tmpfs-only, no sops; the paperless-gpt pattern) into `/run/paperless-facts/token` (0400, service user)                       |
| `paperless-facts-sync.service`  | Two `ExecStart` lines, `snapshot` (copy every document of the instance into `/var/lib/paperless-facts/corpus`) then `sweep --resume` (read the documents not yet read in this mode and pipeline into the ledger). Both run, in order, because the unit is `Type=oneshot`: those are the only service units systemd allows more than one `ExecStart=` (its manual), and a failed snapshot stops the sweep. The first run on 2026-12-20 copied 7199 documents (1191 without text) in about 2.5 min and read 7168 of them in 8m46s (31 skipped, 0 failed): 11m35s in all, 323 MB at peak, well under `TimeoutStartSec=30min` and `MemoryMax=1G`; an hourly run reads only what is new |
| `paperless-facts-sync.timer`    | Hourly at `:17`, `Persistent`, so a run missed over a downtime catches up at the next boot                                                                                                                      |

- **The token is create-only within a boot.** `drf_create_token` always adds a token, so the mint keeps an existing token until the file is gone (`/run` is tmpfs: one new token per boot, none per deploy).
- **The roster is the company master data, read at run time.** The sync unit bind-mounts `/home/lars/projects/company-master-data/data/companies` read-only at `/run/paperless-facts-roster`. Without it a tax ID of the owner's entities is one the document lists without a role, so an empty or missing roster fails the sync before anything is read.
- **State is derived.** `/var/lib/paperless-facts` (corpus and ledger) is rebuilt by one sync and is in no backup set.
- **The reading is code only.** No model or judge client exists in the deployed package; the model and judge rows are open upstream (`TODO_LIST.md` of the repository).

## Integration surfaces

| Surface        | Where                                                                                                                                       | Notes                                                                                    |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------- |
| flake input    | `flake.nix` (`paperless-facts`, `git+ssh://git@github.com/LarsArtmann/paperless-facts?ref=refs/heads/master`)                               | master-tracking float; the GitHub twin of the Forgejo-primary repository                 |
| package        | `inputs.paperless-facts.packages.<system>.paperless-facts`                                                                                  | built by the upstream flake (its own `vendorHash.nix`)                                   |
| module         | `modules/nixos/services/paperless-facts.nix` (enabled in `configuration.nix`)                                                               | `services.paperless-facts.{enable,package,port,user,group,roster,timerOnCalendar}`       |
| port           | `lib/ports.nix` (`paperless-facts` = 8124)                                                                                                  | loopback only                                                                            |
| vHost          | registry entry, `vHost.layer = "protected"`                                                                                                 | oauth2-proxy forward-auth outside the LAN, LAN bypass: the API has no sign-in of its own |
| DNS            | `platforms/common/dns-local.nix` (`paperless-facts`)                                                                                        | resolves on evo-x2 and its failover peer                                                 |
| dashboard tile | "Paperless Facts", group Finance, `paperless-ngx.png`                                                                                       | links to `https://paperless-facts.home.lan`                                              |
| Gatus          | "Paperless Facts health" (`/healthz`), "Paperless Facts ledger" (`/api/review`, 200 with a `documents` body)                                | the second is red until the first sync has read the corpus                               |
| catalog        | `services.catalog.paperless-facts`                                                                                                          | platform truth (ADR-008)                                                                 |
| guards         | `checks.x86_64-linux.paperless-facts-units` and `paperless-facts-cli`                                                                       | the unit contract and the flags of the locked binary                                     |
| CI             | `.forgejo/workflows/ci.yml` in the repository (build, vet, race tests) and the Hydra jobset `paperless-facts` (`services.hydra-ci.jobsets`) | the jobset builds the flake's checks from the Forgejo mirror                             |
| mirror         | `services.forgejo.canonicalRepos` (`paperless-facts`)                                                                                       | phase 5 attaches the GitHub push mirror on the deploy that carries the entry             |

## Ops

```bash
# the three units and the timer
systemctl status paperless-facts paperless-facts-token paperless-facts-sync.timer
# a sync by hand (what the timer does); the progress is on stderr
sudo systemctl start paperless-facts-sync.service && journalctl -u paperless-facts-sync -n 30
# the answers, from a LAN client (no sign-in inside the LAN)
curl -s https://paperless-facts.home.lan/api/census?format=text
curl -s https://paperless-facts.home.lan/api/documents/<id>/facts
curl -s 'https://paperless-facts.home.lan/api/review?limit=20'
```

- **A revoked or missing token**: the snapshot answers 401 and the sync fails. `sudo unlink /run/paperless-facts/token && sudo systemctl restart paperless-facts-token.service`, then start the sync again.
- **`no company master data at /run/paperless-facts-roster`**: the checkout is missing or empty on the host. Restore it; the next run reads it.
- **`Paperless did not answer on http://127.0.0.1:2892/api/documents/ within 180s`**: `paperless-web` is down or still starting (the gate waits 3 minutes). Check Paperless first.
- **The build fails on a vendor hash mismatch** (`got: sha256-…` for the paperless-facts FOD): an upstream commit changed `go.mod` or `go.sum` without re-deriving `vendorHash.nix`. The fix belongs upstream: `buildflow -s nix-hash-fix --fix` in the repository, push, then `nix flake update paperless-facts` here. Never patch the hash in this repository.
- **`[Infrastructure:server.listen_failed] listen on 127.0.0.1:8124: bind: address already in use`**, then `start-limit-hit`: something else on the host serves the registry port (2026-12-19, 23:39 to 2026-12-20 03:06: a dashboard tried by hand on the same number). Find it with `ss -ltnp | grep 8124` and read its command line; a hand-run trial belongs on a scratch port. Once it is gone the unit stays down until the next switch, because five failures in 25 s hit the start limit: `sudo systemctl reset-failed paperless-facts.service && sudo systemctl start paperless-facts.service`.
- **The vHost answers 404 with Caddy's not-found page on every path, and `/var/log/caddy/access-paperless-facts.home.lan.log` is never created**: the running Caddy serves an older configuration. With `admin off` a new Caddyfile is read by `caddy run` alone, and on 2026-12-19 23:39:07 the unit's stop timed out inside the switch, its own `Restart=always` started it again BEFORE `setting up /etc`, and it loaded the previous generation's file (120 hosts against 122): both sites of this service were missing for 16 hours while the rendered file carried them. Compare the hosts Caddy loaded (`/var/lib/caddy/.config/caddy/autosave.json`, written at each start) with the rendered file (`caddy adapt --config /etc/caddy/caddy_config --adapter caddyfile`), then `sudo systemctl restart caddy.service` (8 s on 2026-12-20 15:25, all vHosts back). Open rows: `docs/todo/services.md`, the two Caddy decision rows.
- **A broken upstream tip** (owner-pin doctrine: the input is never pinned): fix it in the repository, push, and re-float.
