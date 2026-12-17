# Hydra (Nix CI: every declared repository built from its Forgejo mirror, every build reported back)

**Module:** `modules/nixos/services/hydra.nix` (`services.hydra-ci`, enabled in `platforms/nixos/system/configuration.nix`); scripts in `_hydra-scripts.nix` and `_hydra-ops.nix` next to it
**Package:** nixpkgs `hydra` `0-unstable-2026-12-03` (the locked nixpkgs), plus `hydra-evaluator`, `hydra-queue-runner`, `hydra-builder`; one carry-patch, `pkgs/hydra-require-nbf.patch`
**Listen:** `127.0.0.1:8121` (web UI; `lib/ports.nix` `hydra`), `127.0.0.1:8122` (queue runner REST; `hydra-queue-runner`), `127.0.0.1:50051` (queue runner gRPC; `hydra-queue-runner-grpc`)
**Web:** `https://hydra.home.lan` (Layer 1: Hydra's own OIDC sign-in through Pocket ID; LAN visitors read without signing in)
**State:** `/var/lib/hydra` (PostgreSQL database `hydra` in the shared cluster, build logs, secrets); `/mnt/pool/backups/hydra` (nightly dump)
**Deploy state:** live since generation 1064 (2026-12-16 22:15); the first night's findings are the last traps of this runbook

## What it is and why

Hydra ([NixOS/hydra](https://github.com/NixOS/hydra), the CI server behind hydra.nixos.org) watches git repositories, evaluates a Nix expression on every change, builds the resulting derivations and shows the state of every job on one page. Here it does that for the repositories listed in `services.hydra-ci.jobsets`, and it is wired into the two forges of this host:

- **Source:** every jobset fetches from the repository's **Forgejo mirror** (`forgejo.home.lan`), with a read-only token. A push into Forgejo (direct, or a mirror sync from GitHub) reaches Hydra's webhook endpoint and triggers the evaluation at once.
- **Feedback:** every build is posted back to Forgejo as a commit status (`Hydra <job>`), with a write token that is used for nothing else.
- **Builds land in this host's store**, so a later deploy substitutes instead of building what Hydra already built.

The evaluation path was chosen from a live experiment on this host (2026-12-15, harness under `~/.cache/hydra-research/exp/`): each jobset is a plain Hydra jobset whose `src` input is the repository, and the expression (`jobExpression` in `_hydra-scripts.nix`) reads the flake from that store path. Hydra's default `restrict-eval` refuses every flake that has an input (`access to URI … is forbidden in restricted mode`), so the evaluator runs with `allow_unrestricted_eval = true`. Flake jobsets (Hydra's `type: 1`) are not used: they store no inputs, so they cannot post commit statuses.

### What a jobset builds

| `kind`      | Jobs taken from the flake                                                           |
| ----------- | ----------------------------------------------------------------------------------- |
| `auto`      | `hydraJobs` if the flake has it, else `checks` (the default; zero-touch onboarding) |
| `checks`    | `checks.<system>`                                                                   |
| `hydraJobs` | `hydraJobs.<system>`                                                                |
| `hosts`     | `config.system.build.toplevel` of every `nixosConfigurations` member                |

`only` narrows the set to named attributes; a name that is not a job fails the evaluation with the list of real ones. Onboarding a repository is one line in `services.hydra-ci.jobsets`; nothing in the repository changes.

### The carry-patch

Hydra's OIDC login on the pinned package requires the `nbf` claim in the ID token (`verify_nbf => 1`, which rejects a token without it). Pocket ID's ID tokens carry no `nbf` (Pocket ID v2.19.3 through its fosite fork: `token/jwt/claims_id_token.go` has no such field). Upstream fixed this in NixOS/hydra#2118 (merged 2026-12-10, after the pinned rev) by adding `require_nbf`; `pkgs/hydra-require-nbf.patch` carries that one line and the provider block sets `require_nbf = 0`. **Lift condition:** drop the patch and the option line when the locked nixpkgs ships a Hydra at or after `2485b9e7d`.

## Units

| Unit                                                                | Runs as              | Job                                                                                                                      |
| ------------------------------------------------------------------- | -------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| `hydra-init`                                                        | `hydra`              | schema setup, directories (upstream; this host adds a timeout and limits)                                                |
| `hydra-secrets`                                                     | root                 | generates the three host secrets once (never rewrites an existing file)                                                  |
| `hydra-forgejo-token`                                               | `forgejo`, then root | mints and revalidates the two Forgejo tokens; installs the derived files                                                 |
| `hydra-server`                                                      | `hydra-www`          | web UI, HTTP API, webhook endpoint (Caddy fronts it)                                                                     |
| `hydra-evaluator`                                                   | `hydra`              | fetches repositories, evaluates jobsets                                                                                  |
| `hydra-queue-runner`                                                | `hydra-queue-runner` | dispatches builds to builders, keeps the queue                                                                           |
| `hydra-builder`                                                     | `hydra-builder`      | executes builds on this host through the nix daemon                                                                      |
| `hydra-notify`                                                      | `hydra-queue-runner` | posts commit statuses to Forgejo                                                                                         |
| `hydra-provision`                                                   | `hydra`              | admin account, project, jobsets, webhooks, the owner's admin role; waits for the server's port first; timer every 15 min |
| `hydra-metrics`                                                     | `hydra`              | textfile collector, every 5 min                                                                                          |
| `hydra-backup`                                                      | `postgres`           | nightly `pg_dump`, 02:50, 14-day retention                                                                               |
| `hydra-update-gc-roots`, `hydra-check-space`, `hydra-compress-logs` | root or `hydra`      | upstream timers, left at upstream defaults                                                                               |
| `hydra-send-stats`                                                  | disabled             | outbound statistics of the public NixOS instance                                                                         |

Everything after `hydra-init` starts from `late-applications.target`: the units wait on Forgejo, the generated secrets and (the server) Pocket ID, so none of them belongs to the boot transaction.

### Secrets and tokens (all generated on this host, none in the repository)

| File (under `/var/lib/hydra`)      | Owner, mode        | Holds                                  | Read by                           |
| ---------------------------------- | ------------------ | -------------------------------------- | --------------------------------- |
| `secrets/webhooks.conf`            | `root:hydra 0440`  | the Forgejo push-webhook secret        | `hydra-server`                    |
| `secrets/provision-password`       | `root:hydra 0440`  | the provisioner's Hydra admin password | `hydra-provision`                 |
| `secrets/builder.token`            | `root:hydra 0440`  | the queue runner's gRPC token          | queue runner and builder          |
| `secrets/forgejo-rw.token`         | `root:hydra 0440`  | Forgejo token, `write:repository`      | `hydra-notify`, `hydra-provision` |
| `secrets/gitea_authorization.conf` | `root:hydra 0440`  | `<forgejo owner> = <write token>`      | `hydra-notify`                    |
| `evaluator/git-credentials`        | `hydra:hydra 0400` | Forgejo token, `read:repository`       | git, run by the evaluator         |

The evaluator's mount namespace hides `/var/lib/hydra/secrets` (`InaccessiblePaths`): an evaluated `flake.nix` runs without `restrict-eval` and can read what the `hydra` user reads, but not the write token or the provisioner password. It can read the fetch credential (it needs it); that token reads repositories and does nothing else. Forgejo's own granularity stops there: v15.0.12 has no scope narrower than `write:repository` for commit statuses and webhooks (`models/auth/access_token_scope.go`), and that scope can also push over HTTPS. The write token is therefore never placed where evaluated code runs.

The evaluator's git configuration (`GIT_CONFIG_GLOBAL`, `gitConfig` in `_hydra-scripts.nix`) maps every GitHub owner in `services.hydra-ci.forgejoMirrors` to its Forgejo mirror with `insteadOf` rules, for the three URL spellings a `flake.lock` can carry. nix 2.35 runs the git CLI for git-type inputs, so the rewrite applies (proven live: the same URL failed with `repository 'https://forgejo.home.lan/…' not found` once rewritten). Inputs of type `github:` are fetched as tarballs and are not rewritten: a locked input whose store path is already valid needs no network (proven), everything else comes from GitHub, which works for public repositories and fails loudly for private ones until a read-only GitHub token exists.

## How to use it

- Open `https://hydra.home.lan`, sign in with Pocket ID. The first sign-in creates the identity; `hydra-provision` makes it administrator on its next run (within 15 minutes, or `sudo systemctl start hydra-provision`).
- Add a repository: one entry in `services.hydra-ci.jobsets` (`name`, `repo` as `owner/name` on Forgejo, optional `branch`, `kind`, `only`, `checkinterval`), then deploy. The provisioner declares the jobset and the webhook.
- Read a failure: the job page shows the evaluation error (a jobset whose evaluation fails shows it on the jobset page) or the build log.
- Stop a build, clear a failed evaluation, bump priority: the UI, as administrator.

## Storage

- `/var/lib/hydra` on the root filesystem: database rows live in the shared PostgreSQL cluster (role `hydra`, peer auth, `pg_trgm` extension, created by `hydra-init`); build logs under `build-logs/` (compressed after three days by `hydra-compress-logs`); evaluator roots under `/nix/var/nix/gcroots/hydra` (upstream's `gc_roots_dir`).
- Hydra's module sets `nix.settings.keep-outputs = true` and `keep-derivations = true` (upstream requirement, so evaluation roots keep their outputs between `hydra-update-gc-roots` runs). The nightly GC and the auto-GC thresholds are unchanged; `keepnr` (default 3 builds per job) bounds what a jobset keeps.
- `/mnt/pool/backups/hydra`: one `pg_dump` per night in custom format, 14 days (`hydra-backup`); registered in the backup freshness alert. Build logs are not backed up: they are reproducible output.

## Monitoring

- Gatus: "Hydra" (`/` answers 200, every 30 seconds) and "Hydra Webhook Endpoint Rejects Unsigned Pushes" (`POST /api/push-gitea` without a signature answers 401, so a broken webhook secret surfaces as a check flip; every 5 minutes, because each probe is a refused request in Hydra's own log).
- Textfile collector `hydra.prom` every 5 minutes: `hydra_last_evaluation_age_seconds`, `hydra_jobsets_with_error`, `hydra_builds_unfinished`, `hydra_builds_failed_last_24h`, `hydra_queue_runner_rest_up`.
- A failing `hydra-*` unit posts the usual failure toast (`onFailure`).

## Traps

- **Default ports collide on this host.** Upstream's web port is 3000 (Forgejo's) and its queue runner REST port is 8080 (SigNoz's); both are moved through `lib/ports.nix`.
- **Upstream's load gate never fires here.** The builder stops scheduling above `load1Threshold` (default 8); this host idles at a load average above 100, so the gate is set out of the way and the builder stops on IO PSI instead (`ioPsiThreshold`, 60).
- **Evaluation is unrestricted.** `allow_unrestricted_eval` is what makes flakes with inputs evaluable; it also lets evaluated code read what the `hydra` user reads. The secrets directory is hidden from the evaluator's namespace for that reason.
- **The expression lives in the store.** In pure evaluation nix ignores search-path entries outside the store (`file 'hydraExprs/jobs.nix' was not found`), and `builtins.getFlake` refuses a string that carries store context (`… is not allowed to refer to a store path`): hence `writeText` and `unsafeDiscardStringContext`.
- **`nix-prefetch-git` prints JSON** unless `PRINT_PATH=1`; its key is `path`.
- **The evaluator needs git's credentials, not a token in the input URL.** Jobset inputs are stored in Hydra's database and shown in its UI; the token lives in `git-credentials`.
- **Statuses go to loopback.** The `gitea_http_url` input is `http://127.0.0.1:3000`, so a status never depends on DNS or the internal certificate; Forgejo allows loopback webhook targets through `ALLOWED_HOST_LIST = external,loopback`.
- **A mirror lag is a build lag.** GitHub-origin repositories reach Forgejo when their mirror syncs; Hydra builds what Forgejo has.
- **Websocket live logs are off** (`services.hydra.ws.enable = false`): the browser-facing endpoint needs its own public listener; the log page falls back to loading the log.
- **The evaluator dies on an include it cannot see.** Hydra's fetch worker (`hydra-fetch-input`, started by the evaluator) reads Hydra's config, and `Config::General` aborts when an `Include` names a file that is missing in its namespace. Hiding the secrets directory from the evaluator therefore made every evaluation fail with `failed to fetch input 'hydraExprs': hydra-fetch-input exited` and no other message. The evaluator now gets a copy of the config without the two includes (`evaluatorConf`).
- **The evaluator needs the `flakes` feature on the nix daemon.** Every jobset evaluates a flake through `builtins.getFlake`; without it nix-eval-jobs fails with `experimental Nix feature 'flakes' is disabled`. The module asserts it.
- **The expression input must be a directory.** `nixexprpath` is resolved inside the input's store path; a bare file gives `jobs.nix` no directory to live in.
- **The job expression has `builtins` only.** nix-eval-jobs evaluates it with no lib: there is no `mapAttrsToList`, and `a or b` is only a select's fallback (`outputs.checks or x`), never an operator between two values.
- **Every `POST` needs a `Referer`.** Hydra answers a request without one with `500 {"error":"POST requests should come from 'http://127.0.0.1:8121/'."}`; the provisioner sends one on its login and on every API call.
- **`after = [ hydra-server.service ]` orders a start, not a listener.** The server opens its port only after its database pool and provider discovery, so the provisioner waits for the port (`hydra-wait-server`) before its first request; at boot it used to fail once and toast.
- **Two token mints in one second collided on Forgejo's token name** (`access token name has been used already`) when a restart hit a running mint. Minted names carry the process id now; a mint that is killed after Forgejo created the token leaves one orphaned token behind.
- **A jobset on an empty repository errors until the first push** (`git rev-parse main` fails in Hydra's cached clone). It heals on the next evaluation.
- **A build of a job is `buildstatus = 0`** when it succeeded (`builds` has no `revision` column; the revision is on the evaluation).
- **The writeShellApplication PATH is `runtimeInputs` plus coreutils.** The provisioner needs `gawk` and `gnused` named there, and NixOS runs shellcheck with the optional checks (SC2012, SC2043).
- **The OIDC secret is a systemd credential, not a file under `/etc`.** `LoadCredential` exposes `hydra-oidc-secret` at `/run/credentials/hydra-server.service/hydra-oidc-secret`; a `client_secret_file` under `/etc/credentials` makes Hydra abort at compile time (`Couldn't open …`). The path is pinned by the module's `extraConfig`.
- **Our unit environment must double `%` in `HYDRA_DATABASE_URL`, and `HYDRA_CONFIG` is `/var/lib/hydra/hydra.conf`.** Systemd parses `%2F` as a specifier; an unescaped URL is ignored with `Invalid slot` (2026-12-17). Upstream's own units escape it in `dbUrlWithAppName`; the provisioner's shared `hydraEnv` does the same.
- **`startLimitBurst` / `startLimitIntervalSec` go at the service attribute level, not in `serviceConfig`.** In `[Service]` systemd logs `Unknown key … ignoring`, so the limits never apply.
- **The database bootstrap is not idempotent on partial failure.** `hydra-init`'s pre-start gates `createuser`/`createdb` on `/var/lib/hydra/.db-created`; if `createdb` fails after `createuser`, every retry fails on `role "hydra" already exists`. A glibc bump leaves `template1` at the old collation version and makes `createdb` fail (`template database "template1" has a collation version mismatch`); `postgresql-collation-refresh` now runs before `postgresql-setup` and `hydra-init` (2026-12-17). To recover a host already in the partial state: create the `hydra` database as `postgres`, touch `/var/lib/hydra/.db-created`, then start `hydra-init`.
- **`psql -c` does not expand `-v` variables.** The provisioner's admin grant pipes the SQL over stdin (`printf … | psql -v u=…`); with `-c` it fails at `SELECT :'u'` (`syntax error at or near ":"`).
- **`builtins.split` puts `null` between the pieces** (and a nested list for each capture group). The job expression's `only` parser must keep the strings only; without it a list of two names carries a `null` into the unknown-job check and the evaluation dies on it (2026-12-17: ten failed evaluations of both jobsets; the VM test passes two names since).
- **The project is `flakes`.** The provisioner declares the jobsets in Hydra's default project, so a jobset is `flakes:systemnix-lint`, its page is `/jobset/flakes/systemnix-lint`, and `/api/jobsets?project=flakes` answers an array (`?project=systemnix` is a 404 page).
- **A failed evaluation leaves no cause in the journal.** The evaluator logs `evaluation failed` at info and writes nothing else; ten failed evaluations of 2026-12-17 (10:03 to 10:29) left only that line. The reason stands on the jobset page and in `jobsets.errormsg` until the next successful evaluation clears it, so read it while it is red.
- **A failed dump left an empty file, and the freshness check read it as a backup.** `pg_dump` creates its output file before it connects; the first night (database absent after the failed init) left two empty `hydra-<date>.dump` files and the check was green on them. The dump is written under a `.part` name and renamed after success; empty dumps are removed on the next run (2026-12-17).
- **`hydra-backup` also runs ten minutes after every boot** (`OnBootSec`), not only at 02:50.
- **The evaluator ends with status 1 when it is stopped**, so every deploy's restart fired the failure toast (`Failed with result 'exit-code'`). `SuccessExitStatus = [ 1 ]` since 2026-12-17; an evaluator that keeps dying still trips the start limit and alerts through it.
- **What the first deploy restarts.** The generation that first carries Hydra changes `nix.conf` (trusted users, `keep-outputs`), Forgejo's webhook host list and Caddy's vHosts: on 2026-12-16 the nix daemon restarted at 22:15:50, Caddy at 22:17:08, Forgejo at 22:18:21. Nix commands of other sessions fail during that restart.
- **A run-once unit needs `Type = "oneshot"` in its `serviceConfig`.** `serviceOneshotDefaults` alone leaves the unit `simple`: `systemctl start` returns before the script has run, and five starts inside ten seconds hit the start limit (2026-12-17: `hydra-metrics` and `hydra-backup`).

## Verify by hand

```bash
systemctl is-active hydra-server hydra-evaluator hydra-queue-runner hydra-builder hydra-notify
curl -s -o /dev/null -w '%{http_code}\n' https://hydra.home.lan/            # 200
curl -s -o /dev/null -w '%{http_code}\n' -X POST https://hydra.home.lan/api/push-gitea -d '{}'   # 401
runuser -u hydra -- psql -X -tA -d hydra -c 'SELECT count(*) FROM jobsetevals;'
systemctl start hydra-provision.service && journalctl -u hydra-provision -n 20 --no-pager
curl -s 'http://127.0.0.1:8121/api/jobsets?project=flakes' | jq -c '.[] | {name, nrtotal, errormsg}'   # every errormsg empty
systemctl start hydra-metrics.service && grep '^hydra_' /var/lib/prometheus-node-exporter/textfile_collectors/hydra.prom
sudo -n sqlite3 -readonly /var/lib/gatus/gatus.db "select endpoint_name, count(*), sum(success) from endpoint_results r join endpoints e on e.endpoint_id = r.endpoint_id where lower(endpoint_name) like '%hydra%' group by endpoint_name;"
```

## Rollback

Set `services.hydra-ci.enable = false` and deploy. The units, the vHost, the DNS name, the Gatus checks and the tile leave with it; `/var/lib/hydra`, the `hydra` role and database in PostgreSQL and the pool dumps stay until removed by hand. The Forgejo webhooks stay registered in Forgejo and fail silently until deleted.
