# Operational scripts of the Hydra layer (modules/nixos/services/
# hydra.nix): the provisioner (Hydra project and jobsets, Forgejo webhooks,
# the owner's admin role), the Pocket ID lookup it depends on, the metrics
# collector and the database backup. A pure function of its arguments; the
# module owns every path, port and option.
{
  lib,
  pkgs,
  forgejoLocalUrl,
  hydraLocalUrl,
  secretsDir,
  pocketIdDataDir,
  backupDir,
  storeDir,
  postgresqlPackage,
  hydraCreateUser,
}:
{
  # Root pre-step of the provisioner: resolves the Pocket ID user id (the
  # OIDC `sub`) of the account that becomes Hydra's human administrator.
  # Writes it to $RUNTIME_DIRECTORY/pocket-id-sub, or an empty file with a
  # journal line when Pocket ID has no such user yet (the grant then waits
  # for a later run; nothing else is blocked).
  resolvePocketIdSub = pkgs.writeShellApplication {
    name = "hydra-provision-pocket-id-sub";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.sqlite
    ];
    text = ''
      set -euo pipefail
      out="$RUNTIME_DIRECTORY/pocket-id-sub"
      : > "$out"
      data_dir="${pocketIdDataDir}/data"
      db="$data_dir/pocket-id.db"
      if [ ! -f "$db" ]; then
        db=""; for candidate in "$data_dir"/*.db; do [ -f "$candidate" ] && db="$candidate" && break; done
      fi
      if [ -z "$db" ] || [ ! -f "$db" ]; then
        echo "hydra-provision: no Pocket ID database yet, admin grant deferred"
        exit 0
      fi
      sub="$(sqlite3 -readonly "$db" "SELECT id FROM users WHERE username = '$1' LIMIT 1;")"
      case "$sub" in
        *[!A-Za-z0-9-]*)
          echo "hydra-provision: Pocket ID user id has unexpected characters, admin grant deferred" >&2
          exit 0
          ;;
      esac
      printf '%s' "$sub" > "$out"
    '';
  };

  # Converges everything the deployment declares, as the `hydra` user over
  # peer-auth PostgreSQL and Hydra's own HTTP API: the break-glass admin
  # account, the project and its jobsets, one push webhook per repository,
  # and the administrator role of the owner's Pocket ID identity. Runs on
  # every boot and deploy and then every quarter hour (the admin grant and
  # the webhooks can only land after their counterparts exist). Never
  # deletes: a jobset removed from the configuration keeps its history.
  provision = pkgs.writeShellApplication {
    name = "hydra-provision";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
      pkgs.jq
      pkgs.gnugrep
      pkgs.gnused
      pkgs.gawk
      postgresqlPackage
    ];
    text = ''
      set -euo pipefail
      umask 077
      work="$RUNTIME_DIRECTORY"
      hydra_url="${hydraLocalUrl}"
      forgejo_url="${forgejoLocalUrl}"

      # 1. Break-glass admin for the provisioner itself. The password is
      #    host-generated and read from the secrets directory; hydra-create-user
      #    takes it on stdin, never as an argument.
      password="$(cat "${secretsDir}/provision-password")"
      printf '%s\n%s\n' "$password" "$password" \
        | "${hydraCreateUser}" "$PROVISION_USER" --role admin --full-name "Hydra provisioner" \
          --email-address "$PROVISION_EMAIL" --password-prompt

      # 2. A session for that account.
      body="$work/login.json"
      printf '{"username":"%s","password":"%s"}\n' "$PROVISION_USER" "$password" > "$body"
      curl --fail --silent --show-error --output /dev/null \
        -c "$work/cookie" --referer "$hydra_url" \
        -H 'Accept: application/json' -H 'Content-Type: application/json' \
        --data "@$body" "$hydra_url/login"
      unlink "$body"
      api() {
        curl --fail --silent --show-error -b "$work/cookie" \
          -H 'Accept: application/json' -H 'Content-Type: application/json' \
          --referer "$hydra_url" "$@"
      }

      # 3. The project and every declared jobset (PUT is create-or-update).
      api --output /dev/null -X PUT --data '{"displayname":"Flakes","enabled":"1","visible":"1"}' \
        "$hydra_url/project/$HYDRA_PROJECT"
      for spec in $HYDRA_JOBSET_SPECS; do
        name="''${spec%%=*}"
        file="''${spec#*=}"
        api --output /dev/null -X PUT --data "@$file" "$hydra_url/jobset/$HYDRA_PROJECT/$name"
        echo "hydra-provision: jobset $HYDRA_PROJECT:$name declared"
      done

      # 4. One push webhook per repository, pointing at Hydra's loopback
      #    listener (no DNS, no TLS between the two services on this host).
      #    The secret stays in files: read from the webhook config, written
      #    to the request body, never on a command line.
      secret="$(awk '$1 == "secret" { print $3 }' "${secretsDir}/webhooks.conf")"
      if ! printf '%s' "$secret" | grep -qE '^[0-9a-f]{32,}$'; then
        echo "hydra-provision: no webhook secret in ${secretsDir}/webhooks.conf" >&2
        exit 1
      fi
      printf 'Authorization: token %s\n' "$(cat "${secretsDir}/forgejo-rw.token")" > "$work/forgejo.auth"
      forgejo_api() {
        curl --fail --silent --show-error -H "@$work/forgejo.auth" \
          -H 'Content-Type: application/json' "$@"
      }
      target="$hydra_url/api/push-gitea"
      body="$work/hook.json"
      printf '{"type":"gitea","events":["push"],"branch_filter":"*","active":true,"config":{"url":"%s","content_type":"json","secret":"%s"}}\n' \
        "$target" "$secret" > "$body"
      for repo in $WEBHOOK_REPOS; do
        id="$(forgejo_api "$forgejo_url/api/v1/repos/$repo/hooks?limit=50" \
          | jq -r --arg url "$target" '[.[] | select(.config.url == $url)] | first | .id // empty')"
        if [ -n "$id" ]; then
          forgejo_api --output /dev/null -X PATCH --data "@$body" "$forgejo_url/api/v1/repos/$repo/hooks/$id"
          echo "hydra-provision: webhook refreshed on $repo"
        else
          forgejo_api --output /dev/null -X POST --data "@$body" "$forgejo_url/api/v1/repos/$repo/hooks"
          echo "hydra-provision: webhook created on $repo"
        fi
      done
      unlink "$body"

      # 5. The owner's Pocket ID identity (created by Hydra at its first
      #    sign-in as <provider>:<sub>) becomes administrator.
      sub="$(cat "$work/pocket-id-sub")"
      if [ -n "$sub" ]; then
        export PGHOST=/run/postgresql PGUSER=hydra PGDATABASE=hydra
        sql="INSERT INTO userroles (username, role) SELECT :'u', 'admin' WHERE EXISTS (SELECT 1 FROM users WHERE username = :'u') ON CONFLICT DO NOTHING; SELECT count(*) FROM userroles WHERE username = :'u' AND role = 'admin';"
        grants="$(printf '%s\n' "$sql" | psql -X -q -tA -v ON_ERROR_STOP=1 -v u="pocket-id:$sub")"
        if [ "$grants" = "1" ]; then
          echo "hydra-provision: Pocket ID identity pocket-id:$sub is administrator"
        else
          echo "hydra-provision: Pocket ID identity pocket-id:$sub has not signed in yet, admin grant deferred"
        fi
      fi
      echo "hydra-provision: converged"
    '';
  };

  # Textfile collector: the queue runner's own Prometheus page passed
  # through, plus four database gauges (a CI that stopped evaluating, a
  # jobset whose evaluation errors, unfinished and recently failed builds)
  # and the builder's floor: the free space of the store beside the
  # percent below which the builder schedules nothing.
  metrics = pkgs.writeShellApplication {
    name = "hydra-metrics";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
      pkgs.gawk
      pkgs.gnused
      postgresqlPackage
    ];
    text = ''
      set -euo pipefail
      umask 077
      export PGHOST=/run/postgresql PGUSER=hydra PGDATABASE=hydra
      query() { psql -X -tA -v ON_ERROR_STOP=1 -c "$1"; }
      out="$(mktemp "$METRICS_DIR/.hydra.XXXXXX")"
      now="$(date +%s)"
      last_eval="$(query 'SELECT coalesce(max(timestamp), 0) FROM jobsetevals;')"
      {
        echo "# HELP hydra_last_evaluation_age_seconds Age of the newest evaluation of any jobset, -1 before the first one."
        echo "# TYPE hydra_last_evaluation_age_seconds gauge"
        if [ "$last_eval" = "0" ]; then
          echo "hydra_last_evaluation_age_seconds -1"
        else
          echo "hydra_last_evaluation_age_seconds $((now - last_eval))"
        fi
        echo "# HELP hydra_jobsets_with_error Jobsets whose last evaluation failed."
        echo "# TYPE hydra_jobsets_with_error gauge"
        echo "hydra_jobsets_with_error $(query 'SELECT count(*) FROM jobsets WHERE enabled = 1 AND errorMsg IS NOT NULL AND length(errorMsg) > 0;')"
        # Which jobset, and why (2026-12-20): the count above said "1
        # whose last evaluation failed" and sent the reader to the web
        # interface for the name. One series per jobset; the message is
        # the evaluation's error, flattened and cut to 200 characters in
        # the database, its backslashes and quotes escaped for the text
        # format there as well (chr(92) is a backslash, chr(34) a quote).
        echo "# HELP hydra_jobset_error One for each enabled jobset whose last evaluation failed: the name label is project:jobset, the message label the evaluation's error."
        echo "# TYPE hydra_jobset_error gauge"
        query "SELECT project || ':' || jobset || chr(9) || replace(replace(replace(left(replace(errorMsg, chr(10), ' '), 200), chr(13), ' '), chr(92), chr(92) || chr(92)), chr(34), chr(92) || chr(34)) FROM jobsets WHERE enabled = 1 AND errorMsg IS NOT NULL AND length(errorMsg) > 0;" \
          | while IFS="$(printf '\t')" read -r name message; do
            [ -n "$name" ] || continue
            echo "hydra_jobset_error{name=\"$name\",message=\"$message\"} 1"
          done
        echo "# HELP hydra_builds_unfinished Builds scheduled or running."
        echo "# TYPE hydra_builds_unfinished gauge"
        echo "hydra_builds_unfinished $(query 'SELECT count(*) FROM builds WHERE finished = 0;')"
        echo "# HELP hydra_builds_failed_last_24h Builds that did not succeed in the last 24 hours."
        echo "# TYPE hydra_builds_failed_last_24h gauge"
        echo "hydra_builds_failed_last_24h $(query "SELECT count(*) FROM builds WHERE finished = 1 AND buildstatus != 0 AND timestamp > $((now - 86400));")"
        echo "# HELP hydra_queue_runner_rest_up Whether the queue runner's REST listener answered at all."
        echo "# TYPE hydra_queue_runner_rest_up gauge"
        if curl -s --output /dev/null --max-time 5 "http://127.0.0.1:$QUEUE_RUNNER_REST_PORT/"; then
          echo "hydra_queue_runner_rest_up 1"
        else
          echo "hydra_queue_runner_rest_up 0"
        fi
        # The builder schedules no build while the store has less free
        # space than its floor, and it says so nowhere: two days of
        # scheduled builds and a silent journal (2026-12-17 to 2026-12-19).
        # Free space is measured as the builder measures it, the blocks a
        # non-root user gets over all blocks; the floor is read from the
        # file the builder reads, 10 where the file does not name it.
        store_free="$(stat -f -c '%a %b' "${storeDir}" | awk '{ printf "%.2f", $1 * 100 / $2 }')"
        builder_floor="$(sed -n 's/^storeAvailThreshold = \([0-9.]*\)$/\1/p' /etc/hydra/builder.toml)"
        builder_floor="''${builder_floor%%$'\n'*}"
        echo "# HELP hydra_builder_store_free_percent Free space of the nix store as the builder measures it: blocks available to a non-root user over all blocks, in percent."
        echo "# TYPE hydra_builder_store_free_percent gauge"
        echo "hydra_builder_store_free_percent ''${store_free:-0}"
        echo "# HELP hydra_builder_store_free_floor_percent The floor below which the builder schedules no build: storeAvailThreshold of the builder's settings."
        echo "# TYPE hydra_builder_store_free_floor_percent gauge"
        echo "hydra_builder_store_free_floor_percent ''${builder_floor:-10}"
        # Written last, so it exists only in a file whose every gauge was
        # read. node_exporter serves a textfile forever, also when its
        # writer died: this stamp is what tells a quiet Hydra from a blind
        # collector.
        echo "# HELP hydra_metrics_published_unix When the collector last read every gauge above."
        echo "# TYPE hydra_metrics_published_unix gauge"
        echo "hydra_metrics_published_unix $now"
      } > "$out"
      chmod 0644 "$out"
      mv -f "$out" "$METRICS_DIR/hydra.prom"
    '';
  };

  # Blocks until the web server answers. `after = [ hydra-server.service ]`
  # orders a oneshot behind the server's START, not behind its listener: the
  # server opens its port only after its database pool and provider discovery,
  # so a provisioner started at boot raced it and failed (VM test, 2026-12-15).
  waitServer = pkgs.writeShellApplication {
    name = "hydra-wait-server";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
    ];
    text = ''
      set -euo pipefail
      url="$1"
      deadline="''${HYDRA_WAIT_SECONDS:-240}"
      waited=0
      # Any HTTP answer counts (no --fail): the question is whether it listens.
      until curl --silent --output /dev/null --max-time 3 "$url"; do
        if [ "$waited" -ge "$deadline" ]; then
          echo "hydra-wait-server: $url did not answer within $deadline s" >&2
          exit 1
        fi
        sleep 2
        waited=$((waited + 2))
      done
    '';
  };

  # Nightly dump of the Hydra database (custom format, postgres superuser
  # over peer auth); build logs and the store are not state of record.
  # pg_dump creates its output file before it connects, so a failed run left an
  # empty `hydra-<date>.dump` behind, and the freshness check read that empty
  # file as a backup (first live night, 2026-12-17: the database did not exist
  # yet). The dump is written under a part name and renamed once pg_dump has
  # succeeded; empty dumps of earlier failed runs are removed.
  backup = pkgs.writeShellScript "hydra-backup" ''
    set -euo pipefail
    dst="${backupDir}/hydra-$(date +%Y-%m-%d).dump"
    part="${backupDir}/.hydra-$(date +%Y-%m-%d).dump.part"
    trap 'rm -f "$part"' EXIT
    ${postgresqlPackage}/bin/pg_dump --format=custom --file="$part" hydra
    chmod 0644 "$part"
    mv -f "$part" "$dst"
    find ${backupDir} -name "hydra-*.dump" -size 0 -delete
    find ${backupDir} -name ".hydra-*.dump.part" -mtime +1 -delete
    find ${backupDir} -name "hydra-*.dump" -mtime +14 -delete
    echo "hydra-backup: wrote $dst"
  '';
}
