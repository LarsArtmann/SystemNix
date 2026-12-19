# Hydra (Nix CI: every declared repository built from its Forgejo mirror, every build reported back)

**Module:** `modules/nixos/services/hydra.nix` (`services.hydra-ci`, enabled in `platforms/nixos/system/configuration.nix`); scripts in `_hydra-scripts.nix` and `_hydra-ops.nix` next to it
**Package:** nixpkgs `hydra` of the locked nixpkgs (`0-unstable-2026-12-03` live since generation 1064; `0-unstable-2026-12-10` from the lock change of 2026-12-17, with the next deploy), plus `hydra-evaluator`, `hydra-queue-runner`, `hydra-builder`; no patch (the `nbf` carry-patch of the first generations was removed on 2026-12-18, `de58c6c43`, once the locked nixpkgs shipped a Hydra that carries the line)
**Listen:** `127.0.0.1:8121` (web UI; `lib/ports.nix` `hydra`), `127.0.0.1:8122` (queue runner REST; `hydra-queue-runner`), `127.0.0.1:50051` (queue runner gRPC; `hydra-queue-runner-grpc`)
**Web:** `https://hydra.home.lan` (Layer 1: Hydra's own OIDC sign-in through Pocket ID; LAN visitors read without signing in)
**State:** `/var/lib/hydra` (PostgreSQL database `hydra` in the shared cluster, build logs, secrets); `/mnt/pool/backups/hydra` (nightly dump)
**Deploy state:** live since generation 1064 (2026-12-16 22:15); the first night's findings are the last traps of this runbook. In tree on 2026-12-18, live with the next deploy: the evaluation jobset, `keep-outputs` off, the five alert rules, the collector's stamp and the battery section §30.

## What it is and why

Hydra ([NixOS/hydra](https://github.com/NixOS/hydra), the CI server behind hydra.nixos.org) watches git repositories, evaluates a Nix expression on every change, builds the resulting derivations and shows the state of every job on one page. Here it does that for the repositories listed in `services.hydra-ci.jobsets`, and it is wired into the two forges of this host:

- **Source:** every jobset fetches from the repository's **Forgejo mirror** (`forgejo.home.lan`), with a read-only token. A push into Forgejo (direct, or a mirror sync from GitHub) reaches Hydra's webhook endpoint and triggers the evaluation at once.
- **Feedback:** every build is posted back to Forgejo as a commit status (`Hydra <job>`), with a write token that is used for nothing else.
- **Builds land in this host's store**, so a later deploy substitutes instead of building what Hydra already built.

The evaluation path was chosen from a live experiment on this host (2026-12-15, harness under `~/.cache/hydra-research/exp/`): each jobset is a plain Hydra jobset whose `src` input is the repository, and the expression (`jobExpression` in `_hydra-scripts.nix`) reads the flake from that store path. Hydra's default `restrict-eval` refuses every flake that has an input (`access to URI … is forbidden in restricted mode`), so the evaluator runs with `allow_unrestricted_eval = true`. Flake jobsets (Hydra's `type: 1`) are not used: they store no inputs, so they cannot post commit statuses.

### What a jobset builds

| `kind`            | Jobs taken from the flake                                                                                                                             |
| ----------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| `auto`            | `hydraJobs` if the flake has it, else `checks` (the default; zero-touch onboarding)                                                                   |
| `checks`          | `checks.<system>`                                                                                                                                     |
| `hydraJobs`       | `hydraJobs.<system>`                                                                                                                                  |
| `hosts`           | `config.system.build.toplevel` of every `nixosConfigurations` member                                                                                  |
| `hostEvaluations` | one job per member of `nixosConfigurations` and `darwinConfigurations` that instantiates `config.system.build.toplevel.drvPath` and builds none of it |

`only` narrows the set to named attributes; a name that is not a job fails the evaluation with the list of real ones. Onboarding a repository is one line in `services.hydra-ci.jobsets`; nothing in the repository changes.

This host declares three jobsets over SystemNix: `systemnix-lint` (four static checks on every commit), `systemnix-hosts` (the toplevel of `kaby` and `broadwell`, hourly) and `systemnix-evaluates` (`hostEvaluations`: every host, `evo-x2` and the Darwin configuration included). An evaluation job is named `<host>-evaluates` and its output is the path of the system derivation it proved. It is the safety net for the host whose toplevel is too heavy a build for this box: a commit that breaks an evaluation is red there before a deploy or a pre-commit hook reaches it. What it costs, measured on this host (2026-12-18, the six derivations instantiated in one `nix eval` process, probe under `~/.cache/hydra/eval-probe/`): 114 seconds and 7.7 GB, against the evaluator's budget of 24.5 GB (`evaluator_max_memory_size`) and its `MemoryMax` of 32 GB. The job depends on nothing of the host's system: the derivation path reaches it as a plain string, because a derivation path with its context would make the system's outputs inputs of the job, and the queue runner builds missing inputs first. What it leaves in the store is its own derivation and its one-line output.

### The former carry-patch

Hydra's OIDC login on the first pinned package (Hydra `0-unstable-2026-12-03`) required the `nbf` claim in the ID token (`verify_nbf => 1`, which rejects a token without it). Pocket ID's ID tokens carry no `nbf` (Pocket ID v2.19.3 through its fosite fork: `token/jwt/claims_id_token.go` has no such field). Upstream fixed this in NixOS/hydra#2118 (merged 2026-12-10, after the first pinned rev) by adding `require_nbf`; `pkgs/hydra-require-nbf.patch` carried that one line, and the provider block still sets `require_nbf = 0`. The locked nixpkgs moved to a Hydra that already carries the line on 2026-12-17, and a patch applied twice fails the build (`Reversed (or previously applied) patch detected`: two deploy attempts of 2026-12-18 died on `hydra-env`). The patch was dropped on 2026-12-18 (`de58c6c43`) and the module uses `pkgs.hydra` as it is. If the lock is ever moved back to a nixpkgs before that Hydra, take the patch from git history (`git show de58c6c43^:pkgs/hydra-require-nbf.patch`) and apply it again; it fails the build the other way round.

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
- **`keep-outputs` is off here, by an explicit decision.** Upstream's module sets `nix.settings.keep-outputs = true` (beside `keep-derivations`, on by default) for the WHOLE nix daemon: the collector then keeps every path that was only needed to BUILD something live, so a nightly `nix-collect-garbage --delete-older-than 7d` reclaims far less. This repository had the setting once and removed it (`docs/archive/NIX-REVIEW.md`, action 4.4), and the 2026-09-29 GC-eviction row lists it as one candidate fix with no decision taken. `services.hydra-ci.nixKeepBuildClosure` (default `false`) forces the pre-Hydra value back. Hydra needs none of it: it keeps what it must through its own roots (`hydra-update-gc-roots`, twice daily at 02:15 and 14:15: the outputs of the `keepnr` newest finished evaluations with new builds, the newest success per job, and every kept or scheduled build; a root it no longer needs is removed once it is 24 hours old). Between two root updates a build that lost an input to the collector fetches or rebuilds it. Generations 1064 to 1069 ran with `keep-outputs = true` (since 2026-12-16 22:15); the flip is live with the next deploy.
- Each evaluated revision of SystemNix leaves one `*-source` copy of the tree in the store (about 143 MB), unrooted; 48 such copies existed on 2026-12-18. The nightly GC removes them once it runs: it is `nix-collect-garbage --delete-older-than 7d` behind the IO-pressure admission, and from 2026-12-12 it was skipped or failed every night. `/nix` read 928 GB with 118 GB free on 2026-12-18.
- This Hydra has no `hydra-gc` and never deletes a database row: evaluations and builds accumulate in PostgreSQL. The database is small (30 builds on 2026-12-18, a 205 KB dump), and `keepnr` bounds what is kept in the store, not what is remembered.
- `/mnt/pool/backups/hydra`: one `pg_dump` per night in custom format, 14 days (`hydra-backup`); registered in the backup freshness alert. Build logs are not backed up: they are reproducible output.

## Monitoring

- Gatus: "Hydra" (`/` answers 200, every 30 seconds) and "Hydra Webhook Endpoint Rejects Unsigned Pushes" (`POST /api/push-gitea` without a signature answers 401, so a broken webhook secret surfaces as a check flip; every 5 minutes, because each probe is a refused request in Hydra's own log).
- Textfile collector `hydra.prom` every 5 minutes: `hydra_last_evaluation_age_seconds`, `hydra_jobsets_with_error`, `hydra_builds_unfinished`, `hydra_builds_failed_last_24h`, `hydra_queue_runner_rest_up`, `hydra_metrics_published_unix` (written last, so it exists only in a file whose every gauge was read).
- SigNoz rules on those gauges (`_signoz-alerts.nix`, channel Discord Alerts), each with an `or absent(...)` branch so a dead collector never reads as healthy: **Hydra Metrics Stale** (the stamp older than 30 minutes; critical), **Hydra Queue Runner Down** (the listener silent for 10 minutes; critical), **Hydra Jobset Error** (a jobset whose last evaluation failed, the first night's silence; warning), **Hydra Builds Stuck** (an unfinished build for two hours; warning) and **Hydra Build Failed** (the failed count rose in the last 15 minutes; warning). Every query was run against the live query engine before it was written (2026-12-18).
- Post-deploy battery §30 (`scripts/lib/hydra-probe.sh`, `./scripts/post-deploy-check.sh --section-30-only`): the server's unit, the web interface and the queue runner's listener, the evaluator's journal since the switch (no failure booked), its mount namespace hiding the secrets, the gauges file and the newest dump.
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
- **A carry-patch outlives the rev it was written for.** The lock moved to a Hydra that already carried the `nbf` line, and the unconditional `patches` entry failed the Hydra build, which is one dependency of evo-x2's toplevel: two deploy attempts stopped on it (2026-12-18, 16:00 and 16:18, `hydra-env`), and the VM test had found it on its own an hour earlier. A patch on a floating upstream package is removed the day the pinned source carries it; a module that keeps one applies it behind a condition on the source.
- **A derivation path in an environment variable builds that derivation.** A `drvPath` string carries a deep context: given to another derivation it makes every output of the first an input of the second, and Hydra's queue runner builds missing inputs before the job. The first version of the evaluation jobset passed the path as it was, and the VM test watched the queue runner build the fixture's whole `toy-system` before `toy-evaluates`. The path is passed through `unsafeDiscardStringContext`; the VM test's section 11 asserts that the host's output does not exist.
- **A Nix binding that only the Python script reads is still unused to Nix.** `tests/test-broadwell-runner.nix` read `{forgejoBasicAuth}` in f-strings of its `testScript` without any assignment: deadnix flagged the binding as unused (the only red job on the board, six revisions long) and the VM test would have died on a `NameError`. In a `''` test script the f-string reads a Python variable; `name = "${name}"` is what assigns the Nix value to it.
- **Two quotes in a row end the Nix string a test script is written in.** `coalesce(errormsg, '')` inside `testScript = '' … ''` closed the script at that column (parse error, 2026-12-18). Write a one-character fallback such as `'none'`.
- **A mirror lag is an evaluation lag.** `lars/SystemNix` is a pull mirror with `mirror_interval: 2h0m0s`: a push on GitHub reaches Hydra when the mirror syncs, at the latest two hours later.
- **A jobset without an error carries an empty string, not NULL.** The evaluator writes `""` over an error it recovered from (`set_jobset_error` in `subprojects/hydra-evaluator/src/evaluate.rs` and `ingest.rs` of Hydra `0-unstable-2026-12-10`), and leaves NULL only on a jobset that never failed. A reader that replaces NULL alone by a placeholder (`coalesce(errormsg, 'none')`) reads every healthy jobset as failed: the fifth VM run of 2026-12-18 saw the jobset "red" half a second after a push. The collector's `length(errorMsg) > 0` and the test's helper treat both as no error.
- **A host that does not evaluate is a red jobset, not a red build or commit status.** nix-eval-jobs reports the job with an error; the evaluator writes `in job ‘<host>-evaluates’:` and the message into the jobset's error and records no build for that host, while the hosts that evaluate get theirs. The commit status of that revision shows only the jobs that evaluated, so what turns red is the jobset's page and the `Hydra Jobset Error` rule (VM test, section 12).

## Verify by hand

```bash
systemctl is-active hydra-server hydra-evaluator hydra-queue-runner hydra-builder hydra-notify
curl -s -o /dev/null -w '%{http_code}\n' https://hydra.home.lan/            # 200
curl -s -o /dev/null -w '%{http_code}\n' -X POST https://hydra.home.lan/api/push-gitea -d '{}'   # 401
runuser -u hydra -- psql -X -tA -d hydra -c 'SELECT count(*) FROM jobsetevals;'
systemctl start hydra-provision.service && journalctl -u hydra-provision -n 20 --no-pager
curl -s 'http://127.0.0.1:8121/api/jobsets?project=flakes' | jq -c '.[] | {name, nrtotal, errormsg}'   # every errormsg empty
systemctl start hydra-metrics.service && grep '^hydra_' /var/lib/prometheus-node-exporter/textfile_collectors/hydra.prom
./scripts/post-deploy-check.sh --section-30-only      # the Hydra section of the battery, read-only
sudo -n sqlite3 -readonly /var/lib/gatus/gatus.db "select endpoint_name, count(*), sum(success) from endpoint_results r join endpoints e on e.endpoint_id = r.endpoint_id where lower(endpoint_name) like '%hydra%' group by endpoint_name;"
```

## Rollback

Set `services.hydra-ci.enable = false` and deploy. The units, the vHost, the DNS name, the Gatus checks and the tile leave with it; `/var/lib/hydra`, the `hydra` role and database in PostgreSQL and the pool dumps stay until removed by hand. The Forgejo webhooks stay registered in Forgejo and fail silently until deleted. The five Hydra rules in `_signoz-alerts.nix` are provisioned only while `services.hydra-ci.enable` is on (the SigNoz module passes the flag), so they leave with the module; without that flag their `or absent(...)` branches would fire for good. The battery's §30 skips by itself, because it first reads whether the unit is enabled.
