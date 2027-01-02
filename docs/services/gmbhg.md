# gmbhg (the HGB annual-statements engine)

The service form of [github:LarsArtmann/GmbH](https://github.com/LarsArtmann/GmbH) (`hgb-engine`): the engine behind the annual statement of a GmbH — its law checkers (43 sections of the HGB), the compliance score, the peer group. It is the first of the four services the owner asked for on 2026-12-31 "as prod services, so they can become part of the data mesh"; the mesh is read as the house's ratified meaning (the constitution's inventory: an owner per domain, a class, a restore path, a runbook, a registry entry), not as a data path.

- Module: `modules/nixos/services/gmbhg.nix` (first party; the flake input `GmbH` is the locked owner repo, never pinned by hand)
- Unit: `gmbhg.service`, user and group `gmbhg`, state `/var/lib/gmbhg/gmbhg.db` (SQLite, WAL)
- Port: `ports.gmbhg` = 8132 (`lib/ports.nix`), loopback only
- Door: `gmbhg.home.lan`, Layer 2 (`vHost.layer = "protected"`: Pocket ID forward-auth outside the LAN, the LAN trusted)
- Tests: `tests/test-gmbhg.nix` (the resolved shape, the module's own assertions tripped once each, the three body patterns through the pinned gatus's own matcher, the YAML layer), `tests/test-gmbhg-vm.nix` (six legs on a running machine), `checks.x86_64-linux.gmbhg-bin` (the binary once)

## How it works

The binary takes three switches from its environment and nothing else narrows its listener: `HOST`, `PORT`, `DB_PATH`. The unit sets `HOST=127.0.0.1`, `PORT=8132`, `DB_PATH=/var/lib/gmbhg/gmbhg.db`, and reads the signing key from a root-owned file systemd hands it (`EnvironmentFile` = the sops template `gmbhg-env`, `/run/secrets/rendered/gmbhg-env`, mode 0400, root: the service user never reads the file). The engine authenticates with stateless HMAC-SHA256 tokens (24 h) over accounts it keeps in SQLite.

Three things the unit pins because the binary offers no switch for them:

- **The register is open.** Upstream's route table registers, signs in and verifies without a token (`Register` at `server/infrastructure/http/handlers/auth_handler.go` reads no setting and has no refusing branch; the 409 is for a user that exists). The unit sets `DEV_MODE` nowhere (an eval assertion refuses it: it unlocks the engine's built-in development users). The door is the vHost's: forward-auth for everything outside the LAN, the LAN trusted like every Layer 2 service. **That is a default taken without the owner** (question g2 of the 2026-12-31 report, unanswered): the row in `docs/todo/services.md` is the ruling.
- **It makes no outbound call.** A grep over the non-test Go sources finds no `http.Get`, `http.Client`, `net.Dial`, `net.Lookup`, `tls.Dial` or websocket constructor (0 call sites). The unit holds `IPAddressAllow=localhost` with `IPAddressDeny=any`: in this system unit the kernel refuses the process every connection but loopback and drops whatever arrives for it from any other address, whatever the binary does later. The bind address (`HOST=127.0.0.1`) keeps the listener off the LAN on its own; the filter is the second lock (the trap below, and the VM test's two control listeners).
- **A start that never answers fails.** `Type=exec` with an `ExecStartPost` that polls `/health` (curl, 30 retries 2 s apart, inside a 90 s budget): the unit is active only once its endpoint answered, and the restart backoff takes over otherwise (the contract the model servers have had since 2026-12-11).

Memory: `MemoryMax=256M` against a measured peak of 10.5 MB after one full verification (25 times the peak). `ProtectSystem=strict`, `ProtectHome`, `PrivateTmp`, the tree's restart policy (`Restart=always`, 5 s, 5 starts in 300 s) and the failure route.

## Integration surfaces

| Surface         | What                                                                                                                                                                                                                                                                                                                        |
| --------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Catalog         | `services.catalog.gmbhg`: subdomain `gmbhg`, port 8132, health path `/health`                                                                                                                                                                                                                                               |
| Local name      | `gmbhg` in `platforms/common/dns-local.nix` (`gmbhg.home.lan` on dnsblockd)                                                                                                                                                                                                                                                 |
| Caddy           | `gmbhg.home.lan`: forward-auth outside the LAN, `reverse_proxy localhost:8132` inside; the probe path `/health`                                                                                                                                                                                                             |
| Gatus (Finance) | `gmbhg`: `/health` every 60 s, `"status":"ok"` and `"version":"` in the body. `gmbhg register`: `/api/v1/companies` every 60 s, the `companies` list and `pagination` (a real read of the store; an error shell carries neither). `gmbhg law catalog`: `/api/v1/verify/laws` every 5 min, at least one law with its section |
| Dashboard       | The tile "GmbH Compliance" (Finance) with the product's own mark (`server/web/static/favicon.svg` of the locked revision, copied into the icon pack as `gmbhg.svg`); it probes liveness                                                                                                                                     |
| Health metric   | `monitored = true`: the liveness row of the system-health collector                                                                                                                                                                                                                                                         |
| Backup          | The registry's backup block: `/mnt/pool/backups/gmbhg`, `gmbhg-db-*.sqlite`, fresh for 25 h                                                                                                                                                                                                                                 |
| Restic          | `services.restic-app-dumps.extraPaths` carries the backup directory (05:45), so the copies ride restic and the offsite Borg job                                                                                                                                                                                             |

## The key

`JWT_SECRET` is the sops secret `gmbhg_jwt_secret` of `platforms/nixos/secrets/gmbhg.yaml` (32 bytes of `/dev/urandom` as 64 hex characters, made by a script that piped the value straight into sops and put it on no command line; one recipient: the host key of evo-x2). No person holds it and none needs to: it signs the engine's own 24 h tokens and nothing else. The secret and the template both restart the unit (`restartUnits`). Rotating it signs nobody out for longer than a day.

```bash
# who may decrypt (names of recipients, never values)
sops cfg platforms/nixos/secrets/gmbhg.yaml 2>/dev/null | head -20
# the count of bytes it decrypts to (never the bytes)
SOPS_AGE_KEY="$AGEK" sops -d --extract '["gmbhg_jwt_secret"]' platforms/nixos/secrets/gmbhg.yaml | tr -d '\n' | wc -c
```

## Live on evo-x2

**Live since 2027-01-02 03:46 CET**, through a deploy from the tree's revision `627a28e62` (generation `system-1111`, another session's). Read on the host that morning: `gmbhg` active (running) since 03:46:08, `/health` 200 with the version of the probed revision, the company list 200 and empty (a fresh register), the first journal without a warning; `gmbhg-backup` ran at once when its timer was started (exit 0, one copy on the pool) and runs next at its nightly time. Not read: the monitor's own rows for the three checks (its API and database answer a credential only); every path they request answered the demanded body from this box.

Proven on the host before the module existed, in a filtered transient unit of the owner (`IPAddressAllow=localhost`, `IPAddressDeny=any`, `MemoryMax=1G`, port 18132, 2026-12-31): `/health` 200 after 10 s; the company list 200; the law catalog 200 with 43 laws; one full verification 200 in 79 ms (the engine created the company itself, `overall_compliance: NON_COMPLIANT`); the LAN address of the host on that port answered `000` in 0.17 ms (the filter holds, in a user unit too); peak 10.5 MB; no journal line naming the key.

## Ops

```bash
# the unit: active (running) only once /health answered
systemctl status gmbhg
journalctl -u gmbhg -n 50
# what the process was handed (names alone, never values)
systemctl show -p Environment gmbhg.service
sudo tr '\0' '\n' < /proc/$(systemctl show -p MainPID --value gmbhg.service)/environ | sed 's/=.*//'
# the three documents, as gatus reads them
curl -s http://127.0.0.1:8132/health
curl -s http://127.0.0.1:8132/api/v1/companies
curl -s http://127.0.0.1:8132/api/v1/verify/laws | head -c 200
# the page, inside the LAN
#   https://gmbhg.home.lan
# a copy by hand, and what it wrote
systemctl start gmbhg-backup && journalctl -u gmbhg-backup -n 5 -o cat
ls -la /mnt/pool/backups/gmbhg
# the copy is a complete database on its own (the WAL folded in)
sqlite3 "file:/mnt/pool/backups/gmbhg/$(ls -t /mnt/pool/backups/gmbhg | head -1)?immutable=1" 'select count(*) from companies'
```

**Restore.** The register lives in `/var/lib/gmbhg/gmbhg.db`. A copy is `/mnt/pool/backups/gmbhg/gmbhg-db-<date>.sqlite` (nightly 03:35 with up to three minutes of jitter, ten minutes after a boot; 14 days on the pool; then restic and the offsite Borg archive). To restore: `systemctl stop gmbhg`, move the database and its `-wal` and `-shm` sidecars aside, copy the chosen file to `/var/lib/gmbhg/gmbhg.db` owned by `gmbhg:gmbhg` mode 0600, `systemctl start gmbhg`; the register (companies, accounts, results) is back as of that night.

**Down.** The page and the three checks fail together: the tile shows red, `gmbhg` pages first (liveness). If `/health` answers and the register check fails, the store is unreadable while the process is up: read the journal, then the directory (`ls -la /var/lib/gmbhg`: the database and the sidecars, the owner).

## Traps

- **The kernel's address filter acts in both directions in a system unit — and a user unit's does not, for a listener.** Measured 2027-01-01, twice. On the host a wildcard listener (`python3 -m http.server`) in a filtered **user** unit answered its LAN address from the host and from the laptop over the wire. In the VM test the same listener in a filtered **system** unit drops the second machine's packets (a timeout), beside an unfiltered twin on the same wire that answers. So a system unit's wildcard listener is contained by the filter; a service that must still reach the internet (contract-automation fetches the ECB's rates) cannot deny `any` and takes a firewall rule instead (its runbook). Two rules: never read a user unit's filter as a system unit's, and prove a containment with the wire it is meant to stop — a refusal of a loopback-bound listener says nothing about the filter.
- **A literal `[` in a gatus `pat()` is a character class.** gatus matches through `filepath.Match` (the separators stripped from both sides); `"laws":[{"section":` as a pattern is an unterminated class and matches nothing, so the check would sit red from its first probe. Written `\[{"section":` it matches. `tests/test-gmbhg.nix` runs every body pattern of the three checks through the pinned gatus's own `pattern.Match`, each against the engine's answer shape and against error shells, and reads the patterns back out of the rendered YAML. No other check in the tree matches a JSON array today; the pre-commit guard looks for `?` and `+` only.
- **Two date rules in one engine.** The company endpoint wants `fiscal_year_end` as `YYYY-MM-DD`; the verification DTO takes `12-31`. And the company endpoint wants the type spelled `GmbH` (one of `GmbH, AG, SE, KGaA, UG, eG, OHG, KG`), where the verification DTO took `gmbh`.
- **`sops-nix.service` does not exist.** Nine sibling modules order `after`/`wants` a unit by that name; on the host it reads `LoadState=not-found`. The pinned sops-nix installs its files in the activation (`setupSecrets`, before any service starts), which is why those units work anyway. This module names no secrets unit on purpose; the pure test pins that.
- **No VM can decrypt a secret of the tree.** sops-nix declares `sopsFile` as a `path`, so a file built in the sandbox cannot stand in for it, and the host key exists on no test machine. The VM test stands in for the activation step alone: it renders the real template's path from a key made at run time, after the real (failing) one, and proves the module's half — the key reaches the process through the template, the unit starts after the activation, a restart keeps it. The decryption is proven on the host: the round trip of the real file under the host key, and the pre-deploy gate's decrypt smoke at every deploy.
- **A passing assertion's message may not render.** sops-nix's template assertion interpolates a nullable owner into its message; forcing every message of a host (to count a module's assertions, say) dies on `cannot coerce null to a string` while the assertion passes. Read a negative leg as "one assertion more than the clean host fails", which forces only failing messages.
- **A list element carries no binary operator.** `{ … } // lib.optionalAttrs … { … }` as an element of `lib.mkMerge [ … ]` is a syntax error; parenthesize the element.
- **A host without the restic module.** `services.restic-app-dumps` is named behind `options ?` (the guard of touchbase and home-assistant-backup), or the module fails every host that has no such option — the pure test's host first.
