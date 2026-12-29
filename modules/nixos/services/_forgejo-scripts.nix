# Forgejo shell scripts: mirror sync, admin setup, OIDC, runner registration
# Extracted from forgejo.nix to keep the module focused on service configuration.
{
  pkgs,
  lib,
  config,
  primaryUser,
  cfg,
  forgejoPkg,
  forgejoUrl,
  stateDir,
  hostName,
  runnerLabels,
  runnerConfigFile,
}:
let
  # 'or {}' so a standalone nixosModules.forgejo consumer that does not import
  # nixosModules.hermes evaluates without error (the deliver script and unit
  # are only wired when hermes is enabled — see forgejo.nix).
  hermesCfg = config.services.hermes or { };
  # The same for CI View: its token unit and deliver script are wired only
  # when the ciview module is enabled (see forgejo.nix).
  civiewCfg = config.services.ciview or { };
  # Shared retry for every call these scripts make to GitHub (2026-12-02).
  # writeShellApplication runs under errexit, so a bare `response=$(curl ...)`
  # dying on ONE blip (curl 6 = name not resolved, 35 = TLS handshake failed)
  # ended the whole run with curl's own exit code: every later phase skipped
  # and an OnFailure page sent for a network hiccup (sync exit 6 at 12:35,
  # exit 35 at 14:47 and 16:47; back-pull lost 1 and 4 of 44 repos at 18:39
  # and 19:31 — dnsblockd's DoT forwarder dials time out in bursts all day).
  # net_retry contract:
  #   exit 0  success; the command's stdout is printed
  #   exit 22 a FINAL answer, never retried (curl -f on an HTTP error, or a
  #           git failure whose stderr names no transport reason)
  #   exit 1  transport failure after NET_TRIES attempts
  # An HTTP error body without -f is still exit 0: the callers' array guards
  # turn those into their own loud failures, unretried.
  # Once one call has spent its whole backoff the host is evidently offline:
  # every later call of that run gets ONE attempt instead of its own (44
  # repos times 75s would outrun the unit's own ceiling), and the first
  # success ends that state. The prelude needs bash and coreutils only.
  netRetryPrelude = ''
    NET_TRIES="''${FORGEJO_NET_TRIES:-5}"
    NET_BACKOFF="''${FORGEJO_NET_BACKOFF:-5}"
    # Every caller runs net_retry inside a command substitution, so a shell
    # variable cannot carry the offline state across calls: it lives in a
    # file that exists while the host is offline.
    NET_DOWN_FILE=$(mktemp)
    rm -f "$NET_DOWN_FILE"
    # git exits 128 for a refused login and for a dead name alike: these
    # stderr signatures are the transport-class ones worth another attempt.
    NET_GIT_TRANSIENT='Could not resolve host|Could not connect|timed out|Connection refused|Connection reset|Connection closed|SSL|TLS|RPC failed|unexpected disconnect|early EOF|Network is unreachable|Unable to connect|hung up unexpectedly|Received HTTP code 5|returned error: 5[0-9][0-9]|Empty reply|Failure when receiving data|framing layer'

    # net_attempt <cmd> [args...]: ONE attempt, the retry's classification
    # point. Every command but git passes straight through. Git states its
    # reason on stderr only, so that stream is captured and read: a failure
    # that names no transport reason (login refused, repository gone) is
    # reported as exit 22, so no backoff is spent on it. `timeout <n> git`
    # is the same call; its exit 124 stays a transport failure.
    net_attempt() {
      case "''${1:-} ''${3:-}" in
        "git "* | "timeout git") ;;
        *)
          "$@"
          return
          ;;
      esac
      local stdout_file stderr_file stderr_text rc=0
      stdout_file=$(mktemp)
      stderr_file=$(mktemp)
      "$@" >"$stdout_file" 2>"$stderr_file" || rc=$?
      stderr_text=$(cat "$stderr_file")
      if [[ "$rc" -eq 128 ]] && [[ ! "$stderr_text" =~ $NET_GIT_TRANSIENT ]]; then
        rc=22
      fi
      cat "$stderr_file" >&2
      cat "$stdout_file"
      rm -f "$stdout_file" "$stderr_file"
      return "$rc"
    }

    # net_retry <what> <cmd> [args...]: runs cmd through net_attempt with
    # stdout captured and retries transport failures with a doubling pause
    # (capped at 60s). <what> names the call in the journal — never put a
    # secret in it.
    net_retry() {
      local what="$1"
      shift
      local try=1 pause="$NET_BACKOFF" out rc=0
      while :; do
        rc=0
        out=$(net_attempt "$@") || rc=$?
        if [[ "$rc" -eq 0 ]]; then
          rm -f "$NET_DOWN_FILE"
          printf '%s\n' "$out"
          return 0
        fi
        if [[ "$rc" -eq 22 ]]; then
          printf '%s\n' "$out"
          return 22
        fi
        if [[ -e "$NET_DOWN_FILE" ]]; then
          echo "Error: $what failed (exit $rc) — offline since the retry before this one; one attempt, not waiting again" >&2
          return 1
        fi
        if [[ "$try" -ge "$NET_TRIES" ]]; then
          : > "$NET_DOWN_FILE"
          echo "Error: $what failed $NET_TRIES time(s) (exit $rc) — later calls in this run get one attempt" >&2
          return 1
        fi
        echo "· $what failed (exit $rc), retry $try/$((NET_TRIES - 1)) in ''${pause}s" >&2
        sleep "$pause"
        try=$((try + 1))
        pause=$((pause * 2))
        [[ "$pause" -gt 60 ]] && pause=60
      done
    }
  '';

  # gh_fetch for the scripts that list on the GitHub API.
  ghFetchPrelude = netRetryPrelude + ''
    # gh_fetch <url>: GitHub API GET under the sync token (no -f).
    gh_fetch() {
      local url="$1"
      net_retry "GitHub API GET $url" curl -sS --compressed --connect-timeout 15 --max-time 120 \
        -H "Authorization: token $GITHUB_TOKEN" "$url"
    }
  '';

in
{
  # "<service>-wait-wan": the ExecStartPre gate for units that talk to GitHub
  # (2026-12-02). A DNS gate passes as soon as dnsblockd answers locally; on
  # the 14:41 boot it did at 14:46:29 while every upstream query still
  # failed, so forgejo-github-sync and forgejo-back-pull started into a dead
  # WAN and spent a run, their later phases and an OnFailure page each. The
  # gate polls DNS → TCP → TLS to the GitHub API and lets the unit start at
  # the first answer; when the budget is spent it fails the unit with one
  # line instead. ANY HTTP status counts as reachable: the probe is
  # unauthenticated on purpose (no secret in a root ExecStartPre) and must
  # not depend on GitHub's API quota. gate-timeout-audit.nix floors every
  # consumer's TimeoutStartSec at budgetSec + margin — a non-default budget
  # has to move that floor too. Blips DURING a run are the scripts' own job
  # (net_retry above).
  wanGateScript =
    {
      serviceName,
      budgetSec ? 900,
      intervalSec ? 5,
    }:
    pkgs.writeShellApplication {
      name = "${serviceName}-wait-wan";
      runtimeInputs = [ pkgs.curl ];
      text = ''
        BUDGET=${toString budgetSec}
        INTERVAL=${toString intervalSec}
        start=$SECONDS
        deadline=$((start + BUDGET))
        last_log=$((start - 60))
        while :; do
          rc=0
          code=$(curl -sS -o /dev/null -w '%{http_code}' --connect-timeout 5 --max-time 15 \
            https://api.github.com/) || rc=$?
          if [[ "$rc" -eq 0 ]]; then
            echo "${serviceName}: GitHub reachable (HTTP ''${code}; DNS → TCP → TLS verified) after $((SECONDS - start))s"
            exit 0
          fi
          if (( SECONDS >= deadline )); then
            echo "${serviceName}: GitHub unreachable after ''${BUDGET}s (last curl exit $rc) — not starting; the timer retries" >&2
            exit 1
          fi
          if (( SECONDS - last_log >= 60 )); then
            last_log=$SECONDS
            echo "${serviceName}: GitHub not reachable yet (curl exit $rc), $((deadline - SECONDS))s of budget left"
          fi
          sleep "$INTERVAL"
        done
      '';
    };
  # Listing endpoint: GET /user/repos?visibility=all&affiliation=owner.
  # The previous endpoint (GET /users/$USER/repos?type=all) only ever returned
  # PUBLIC repos — private repos were never auto-mirrored (only the two in the
  # declarative forgejo-repos list were). affiliation=owner covers owned
  # public+private+forks; org/collaborator repos stay out of scope (they were
  # never mirrored either — every live mirror is LarsArtmann-owned, verified
  # 2026-09-18).
  #
  # Push mirrors REMOVED (dead code, never worked): the POST omitted the
  # mandatory `interval` field, so forgejo's time.ParseDuration("") 400'd on
  # ALL 18 attempts ever journaled — no push mirror was ever created. A push
  # mirror on a PULL mirror is also incoherent here (the next pull clobbers
  # any forgejo-side commit), so the step is gone rather than fixed. If
  # forgejo→GitHub push is ever wanted, re-add the POST with interval: "8h"
  # AND first settle the pull-vs-push clobber design.
  mirrorGithubScript = pkgs.writeShellApplication {
    name = "forgejo-mirror-github";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
      pkgs.gh
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.gawk
    ];
    text = ghFetchPrelude + ''
      REPOS_FILE=$(mktemp)
      ORGS_FILE=$(mktemp)
      trap 'rm -f "$REPOS_FILE" "$ORGS_FILE"' EXIT

      FORGEJO_URL="${forgejoUrl}"
      FORGEJO_OWNER="${primaryUser}"
      FORGEJO_TOKEN="''${FORGEJO_TOKEN:-}"
      GITHUB_TOKEN="''${GITHUB_TOKEN:-}"
      GITHUB_USER="''${GITHUB_USER:-$(gh api user -q .login 2>/dev/null || echo "")}"

      if [[ -z "$FORGEJO_TOKEN" ]]; then
        echo "Error: FORGEJO_TOKEN not set (is forgejo-generate-token.service healthy?)"
        exit 1
      fi

      if [[ -z "$GITHUB_TOKEN" ]]; then
        echo "Error: GITHUB_TOKEN not set"
        echo "Create a token at https://github.com/settings/tokens (needs repo scope)"
        exit 1
      fi

      if [[ -z "$GITHUB_USER" ]]; then
        echo "Error: Could not detect GitHub username"
        echo "Set GITHUB_USER in sops secrets"
        exit 1
      fi

      # Fail loud on non-array listing responses (rate limit, auth failure,
      # HTML error pages): without this guard .[] yields nothing, `length` sees
      # <100, the loop breaks, and the run reports success with ZERO repos
      # processed — a phantom green that silently stops all mirror creation.
      gh_list_guard() {
        if ! echo "$1" | jq -e 'type == "array"' > /dev/null; then
          echo "Error: $2 did not return an array:"
          echo "$1" | jq -r '.message // tostring' 2>/dev/null | head -3
          exit 1
        fi
      }

      echo "Fetching repositories for GitHub user: $GITHUB_USER (owned, public+private)"

      page=1
      while true; do
        response=$(gh_fetch "https://api.github.com/user/repos?visibility=all&affiliation=owner&per_page=100&page=$page")
        gh_list_guard "$response" "GitHub repo listing (page $page)"
        echo "$response" | jq -r --arg owner "$FORGEJO_OWNER" \
          '.[] | "\($owner)|\(.name)|\(.clone_url)|\(.private)|\(.description // "")"' >> "$REPOS_FILE"
        [[ $(echo "$response" | jq 'length') -lt 100 ]] && break
        page=$((page + 1))
      done

      # ALL orgs the token can see (owner directive 2026-10-02: full backups
      # include every org). Each org mirrors into a same-named forgejo org
      # namespace; private org repos appear when the token has access.
      page=1
      while true; do
        response=$(gh_fetch "https://api.github.com/user/orgs?per_page=100&page=$page")
        gh_list_guard "$response" "GitHub org listing (page $page)"
        echo "$response" | jq -r '.[].login' >> "$ORGS_FILE"
        [[ $(echo "$response" | jq 'length') -lt 100 ]] && break
        page=$((page + 1))
      done
      sort -u -o "$ORGS_FILE" "$ORGS_FILE"

      while read -r org; do
        [[ -z "$org" ]] && continue
        echo "Fetching repositories for GitHub org: $org"
        page=1
        while true; do
          response=$(gh_fetch "https://api.github.com/orgs/$org/repos?type=all&per_page=100&page=$page")
          gh_list_guard "$response" "GitHub org repo listing: $org (page $page)"
          echo "$response" | jq -r --arg owner "$org" \
            '.[] | "\($owner)|\(.name)|\(.clone_url)|\(.private)|\(.description // "")"' >> "$REPOS_FILE"
          [[ $(echo "$response" | jq 'length') -lt 100 ]] && break
          page=$((page + 1))
        done
      done < "$ORGS_FILE"

      FAILED=0

      # The migrate endpoint is uid-keyed: resolve the forgejo user's uid once.
      FJ_USER_UID=$(curl -s -H "Authorization: token $FORGEJO_TOKEN" \
        "$FORGEJO_URL/api/v1/user" | jq -r '.id // empty' 2>/dev/null)
      if [[ ! "$FJ_USER_UID" =~ ^[0-9]+$ ]]; then
        echo "Error: could not resolve forgejo user id via $FORGEJO_URL/api/v1/user"
        exit 1
      fi

      # org create-if-missing; echoes the org's numeric forgejo id, or fails.
      # A transient org-GET failure is self-healing: the create POST 422s
      # (already exists) and the re-GET then resolves the id.
      ensure_org() {
        local org="$1" org_id code
        org_id=$(curl -s -H "Authorization: token $FORGEJO_TOKEN" \
          "$FORGEJO_URL/api/v1/orgs/$org" | jq -r '.id // empty' 2>/dev/null)
        # NOTE: progress output MUST go to stderr — the caller captures this
        # function's stdout as the numeric org id.
        if [[ ! "$org_id" =~ ^[0-9]+$ ]]; then
          code=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
            -H "Authorization: token $FORGEJO_TOKEN" \
            -H "Content-Type: application/json" \
            "$FORGEJO_URL/api/v1/orgs" \
            -d "$(jq -n --arg u "$org" '{username: $u}')")
          if [[ "$code" == "200" || "$code" == "201" ]]; then
            echo "  + Created forgejo org: $org" >&2
            org_id=$(curl -s -H "Authorization: token $FORGEJO_TOKEN" \
              "$FORGEJO_URL/api/v1/orgs/$org" | jq -r '.id // empty' 2>/dev/null)
          else
            echo "  ✗ Failed to create forgejo org $org (HTTP $code)" >&2
            return 1
          fi
        fi
        [[ "$org_id" =~ ^[0-9]+$ ]] || return 1
        echo "$org_id"
      }

      while IFS='|' read -r dest name clone_url private description; do
        [[ -z "$name" ]] && continue

        existing=$(curl -s -o /dev/null -w "%{http_code}" \
          -H "Authorization: token $FORGEJO_TOKEN" \
          "$FORGEJO_URL/api/v1/repos/$dest/$name")

        if [[ "$existing" == "200" ]]; then
          echo "✓ Already mirrored: $dest/$name"
          continue
        fi

        dest_uid="$FJ_USER_UID"
        if [[ "$dest" != "$FORGEJO_OWNER" ]]; then
          if ! dest_uid=$(ensure_org "$dest"); then
            echo "  ✗ Failed (org unavailable): $dest/$name"
            FAILED=$((FAILED + 1))
            continue
          fi
        fi

        # Clear any orphan git dir left by an interrupted migrate (past OOM/crash).
        # This is safe: the GET above confirmed the repo has NO DB record, so the
        # endpoint can only touch unadopted on-disk dirs, never a registered repo.
        # 204 = orphan deleted, 404 = no orphan existed (normal for never-migrated repos).
        curl -s -o /dev/null -X DELETE \
          -H "Authorization: token $FORGEJO_TOKEN" \
          "$FORGEJO_URL/api/v1/admin/unadopted/$dest/$name"

        echo "→ Mirroring: $dest/$name"

        code=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
          -H "Authorization: token $FORGEJO_TOKEN" \
          -H "Content-Type: application/json" \
          "$FORGEJO_URL/api/v1/repos/migrate" \
          -d "$(jq -n \
            --arg name "$name" \
            --arg clone_url "$clone_url" \
            --argjson private "$private" \
            --arg description "$description" \
            --arg auth_token "$GITHUB_TOKEN" \
            --arg uid "$dest_uid" \
            '{
              clone_addr: $clone_url,
              repo_name: $name,
              uid: ($uid | tonumber),
              auth_token: $auth_token,
              private: $private,
              description: $description,
              mirror: true,
              wiki: true,
              labels: true,
              issues: true,
              pull_requests: true,
              releases: true,
              milestones: true,
              service: "git"
            }')")

        if [[ "$code" == "200" || "$code" == "201" ]]; then
          echo "  ✓ Created mirror: $dest/$name"
        else
          echo "  ✗ Failed (HTTP $code): $dest/$name"
          FAILED=$((FAILED + 1))
        fi
      done < "$REPOS_FILE"

      count=$(wc -l < "$REPOS_FILE")
      org_count=$(awk -F'|' -v owner="$FORGEJO_OWNER" '$1 != owner' "$REPOS_FILE" | wc -l)
      echo "✓ Done! $count repos processed ($((count - org_count)) user + $org_count org), $FAILED failed"

      if [[ "$FAILED" -gt 0 ]]; then
        exit 1
      fi
    '';
  };

  # Rename/transfer/deletion reconciliation for pull mirrors.
  #
  # WHY THIS EXISTS: Forgejo v15 hardens pull mirrors against SSRF by setting
  # http.followRedirects=false on every mirror (ModernizePullMirrorConfig).
  # GitHub answers renamed/transferred repos with a 301 redirect — so the
  # moment a repo moves, its Forgejo mirror STOPS syncing (git refuses the
  # redirect) and the mirror freezes at the pre-move state. Nothing else
  # repairs this: the mirror API has no "update pull-mirror address"
  # endpoint (verified against the deployed swagger.v1.json), and the mirror
  # scripts are name-keyed create-if-missing (a rename also creates a
  # DUPLICATE mirror under the new name while the stale one stays broken).
  #
  # Classes handled (safe-by-default):
  #   renamed within account  → phase 1 creates the new-name mirror; this
  #                             script deletes the stale-name mirror ONLY
  #                             after the canonical mirror exists AND the
  #                             same verdict was seen on a previous run
  #                             (state file, two-run confirmation).
  #   transferred away        → REPORT ONLY (frozen archive kept; owner
  #                             decides: delete or re-mirror into an org).
  #   upstream deleted        → REPORT ONLY (the Forgejo copy is the only
  #                             remaining copy — 32 such archives exist).
  #   transient probe failure → retry next run, never classify.
  reconcileMirrorsScript = pkgs.writeShellApplication {
    name = "forgejo-reconcile-mirrors";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
      pkgs.gh
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.gawk
    ];
    text = ghFetchPrelude + ''
      FORGEJO_URL="${forgejoUrl}"
      FORGEJO_OWNER="${primaryUser}"
      FORGEJO_TOKEN="''${FORGEJO_TOKEN:-}"
      GITHUB_TOKEN="''${GITHUB_TOKEN:-$(gh auth token 2>/dev/null || echo "")}"
      GITHUB_USER="''${GITHUB_USER:-$(gh api user -q .login 2>/dev/null || echo "")}"
      STATE_DIR="''${XDG_STATE_HOME:-$HOME/.local/state}/forgejo-mirror-reconcile"
      PENDING="$STATE_DIR/pending-deletes.txt"
      # node_exporter textfile dir (sticky 1777): this unit is the ONLY writer of
      # forgejo_mirror_reconcile.prom, so mktemp+mv over an own-owned target is
      # legal without CAP_FOWNER. Best-effort: a foreign-owned leftover must
      # WARN (metrics go stale -> gatus fires), never fail the reconcile.
      # Env override exists for fixture tests (stubbed runs redirect it).
      TEXTFILE_DIR="''${FORGEJO_MIRROR_TEXTFILE_DIR:-/var/lib/prometheus-node-exporter/textfile_collectors}"
      publish_prom() {
        if [[ ! -d "$TEXTFILE_DIR" ]]; then
          echo "  (metrics: textfile dir absent — skipping prom publish)"
          return 0
        fi
        local tmp
        tmp=$(mktemp "$TEXTFILE_DIR/forgejo_mirror_reconcile.XXXXXX") || {
          echo "  warn: mktemp in textfile dir failed"
          return 0
        }
        cat > "$tmp"
        chmod 644 "$tmp"
        mv "$tmp" "$TEXTFILE_DIR/forgejo_mirror_reconcile.prom" 2>/dev/null || {
          echo "  warn: cannot publish forgejo_mirror_reconcile.prom (foreign-owned leftover?)"
          rm -f "$tmp"
        }
      }

      if [[ -z "$FORGEJO_TOKEN" || -z "$GITHUB_TOKEN" || -z "$GITHUB_USER" ]]; then
        echo "Error: FORGEJO_TOKEN / GITHUB_TOKEN / GITHUB_USER must all be set"
        exit 1
      fi

      mkdir -p "$STATE_DIR"
      touch "$PENDING"
      CANONICAL=$(mktemp)
      ORGS=$(mktemp)
      FJMIRRORS=$(mktemp)
      STALE=$(mktemp)
      DELETED=$(mktemp)
      TRANSFERRED=$(mktemp)
      PENDING_NEW=$(mktemp)
      PENDING_TMP=$(mktemp)
      trap 'rm -f "$CANONICAL" "$ORGS" "$FJMIRRORS" "$STALE" "$DELETED" "$TRANSFERRED" "$PENDING_NEW" "$PENDING_TMP"' EXIT

      echo "=== Forgejo mirror reconciliation (owner: $GITHUB_USER) ==="

      # 1. Canonical GitHub owner/name pairs — user repos + ALL org repos
      # (the mirror script's listing sources; org-inclusive since 2026-10-02).
      page=1
      while true; do
        response=$(gh_fetch "https://api.github.com/user/repos?visibility=all&affiliation=owner&per_page=100&page=$page")
        n=$(echo "$response" | jq -r 'if type == "array" then length else -1 end') || n=""
        [[ -z "$n" || "$n" == "-1" ]] && { echo "Error: GitHub listing failed: $(echo "$response" | jq -r '.message // "unknown"')"; exit 1; }
        echo "$response" | jq -r '.[] | "\(.owner.login)/\(.name)"' | tr '[:upper:]' '[:lower:]' >> "$CANONICAL"
        [[ "$n" -lt 100 ]] && break
        page=$((page + 1))
      done

      page=1
      while true; do
        response=$(gh_fetch "https://api.github.com/user/orgs?per_page=100&page=$page")
        n=$(echo "$response" | jq -r 'if type == "array" then length else -1 end') || n=""
        [[ -z "$n" || "$n" == "-1" ]] && { echo "Error: GitHub org listing failed: $(echo "$response" | jq -r '.message // "unknown"')"; exit 1; }
        echo "$response" | jq -r '.[].login' | tr '[:upper:]' '[:lower:]' >> "$ORGS"
        [[ "$n" -lt 100 ]] && break
        page=$((page + 1))
      done
      sort -u -o "$ORGS" "$ORGS"

      while read -r org; do
        [[ -z "$org" ]] && continue
        page=1
        while true; do
          response=$(gh_fetch "https://api.github.com/orgs/$org/repos?type=all&per_page=100&page=$page")
          n=$(echo "$response" | jq -r 'if type == "array" then length else -1 end') || n=""
          [[ -z "$n" || "$n" == "-1" ]] && { echo "Error: GitHub org repo listing failed ($org): $(echo "$response" | jq -r '.message // "unknown"')"; exit 1; }
          echo "$response" | jq -r --arg org "$org" '.[] | "\($org)/\(.name)"' | tr '[:upper:]' '[:lower:]' >> "$CANONICAL"
          [[ "$n" -lt 100 ]] && break
          page=$((page + 1))
        done
      done < "$ORGS"
      sort -u -o "$CANONICAL" "$CANONICAL"

      # 2. Forgejo pull mirrors, as GitHub-style owner/name pairs: the user
      # namespace maps to $GITHUB_USER, every mirrored org namespace keeps
      # its org login. Out-of-scope namespaces (e.g. the local `starred` org
      # whose upstreams are strangers' repos by design) are skipped and
      # counted, never reconciled.
      skipped_out_of_scope=0
      page=1
      while true; do
        response=$(curl -s -H "Authorization: token $FORGEJO_TOKEN" \
          "$FORGEJO_URL/api/v1/user/repos?limit=50&page=$page")
        n=$(echo "$response" | jq -r 'if type == "array" then length else -1 end') || n=""
        [[ -z "$n" || "$n" == "-1" ]] && { echo "Error: Forgejo listing failed: $(echo "$response" | jq -r '.message // "unknown"')"; exit 1; }
        while IFS=$'\t' read -r login name; do
          [[ -z "$login" ]] && continue
          if [[ "''${login,,}" == "''${FORGEJO_OWNER,,}" ]]; then
            echo "$GITHUB_USER/$name" >> "$FJMIRRORS"
          elif grep -qixF "$login" "$ORGS"; then
            echo "$login/$name" >> "$FJMIRRORS"
          else
            skipped_out_of_scope=$((skipped_out_of_scope + 1))
          fi
        done < <(echo "$response" | jq -r '.[] | select(.mirror == true) | "\(.owner.login)\t\(.name)"')
        [[ "$n" -lt 50 ]] && break
        page=$((page + 1))
      done

      total=$(wc -l < "$FJMIRRORS")

      # 3. Stale = forgejo pairs no longer canonical upstream.
      sort -u -o "$FJMIRRORS" "$FJMIRRORS"
      comm -23 <(tr '[:upper:]' '[:lower:]' < "$FJMIRRORS" | sort -u) "$CANONICAL" > "$STALE"
      stale_count=$(wc -l < "$STALE")

      # 4. Classify each stale pair by probing its (old) GitHub path.
      # gh api prints HTTP error BODIES to stdout even on failure (live-proven
      # 2026-09-18: every 404 leaked {"message":"Not Found",...} into $probe and
      # upstream-deleted repos misclassified as "transferred" with a garbage
      # owner). Trust the EXIT CODE plus an owner/name shape check, never the
      # captured stdout alone.
      # pending-deletes.txt switched to owner/name PAIRS 2026-10-02; the live
      # file was empty (0 pending) at the switch, any legacy flat name simply
      # never matches a pair and ages out — pending only gates deletes, never
      # causes them.
      : > "$PENDING_NEW"
      while read -r lower_pair; do
        # recover the original-case forgejo pair for API calls
        pair=$(grep -ixF "$lower_pair" "$FJMIRRORS" | head -1)
        gh_owner="''${pair%%/*}"
        name="''${pair##*/}"
        # errexit-safe: a 404/network failure must not kill the loop
        rc=0
        probe=$(gh api "repos/$gh_owner/$name" --jq .full_name 2>/dev/null) || rc=$?
        if [[ "$rc" -eq 0 && "$probe" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
          :
        elif [[ "$rc" -eq 0 ]]; then
          # exit 0 but no owner/name shape (jq oddity) — never classify on garbage
          echo "  unresolved probe (will retry): $pair (raw: ''${probe:0:60})"
          continue
        else
          # gh HTTP/network error — 404 is the overwhelmingly common case here
          # (the pair is already absent from the listing). A rare network blip
          # misclassifies as archived for ONE report-only run; next run heals.
          echo "$pair" >> "$DELETED"
          continue
        fi
        up_owner="''${probe%%/*}"
        up_name="''${probe##*/}"
        if [[ "''${up_owner,,}" == "''${gh_owner,,}" ]]; then
          if grep -qxF "''${up_owner,,}/''${up_name,,}" "$CANONICAL" && grep -ixF "$up_owner/$up_name" "$FJMIRRORS" &>/dev/null; then
            # canonical-named mirror already exists → stale copy is redundant.
            # Two-run confirmation: delete only when the verdict repeats.
            if grep -qxF "$lower_pair" "$PENDING"; then
              # forgejo-side owner: user namespace maps back to FORGEJO_OWNER
              if [[ "''${gh_owner,,}" == "''${GITHUB_USER,,}" ]]; then
                fj_owner="$FORGEJO_OWNER"
              else
                fj_owner="$gh_owner"
              fi
              is_mirror=$(curl -s -H "Authorization: token $FORGEJO_TOKEN" \
                "$FORGEJO_URL/api/v1/repos/$fj_owner/$name" | jq -r '.mirror // false')
              if [[ "$is_mirror" == "true" ]]; then
                code=$(curl -s -o /dev/null -w "%{http_code}" -X DELETE \
                  -H "Authorization: token $FORGEJO_TOKEN" \
                  "$FORGEJO_URL/api/v1/repos/$fj_owner/$name")
                if [[ "$code" == "204" || "$code" == "200" ]]; then
                  echo "  healed rename: deleted stale '$pair' (canonical '$up_owner/$up_name' mirrored)"
                else
                  echo "  FAILED to delete stale '$pair' (HTTP $code) — kept"
                  echo "$lower_pair" >> "$PENDING_NEW"
                fi
              else
                echo "  refusing to delete '$pair': no longer a pull mirror"
              fi
              grep -vxF "$lower_pair" "$PENDING" > "$PENDING_TMP" || true
              mv "$PENDING_TMP" "$PENDING"
            else
              echo "  rename confirmed (1st pass, will delete next run): $pair → $up_owner/$up_name"
              echo "$lower_pair" >> "$PENDING_NEW"
            fi
          else
            # canonical mirror not created yet — the mirror phase creates it; reset any pending verdict
            echo "  rename pending creation: $pair → $up_owner/$up_name"
            grep -vxF "$lower_pair" "$PENDING" > "$PENDING_TMP" || true
            mv "$PENDING_TMP" "$PENDING"
          fi
        else
          echo "$pair ($probe)" >> "$TRANSFERRED"
        fi
      done < "$STALE"
      mv "$PENDING_NEW" "$PENDING"

      # Persist the stale set for the dead-mirror collector
      # (forgejo-mirror-health). known-stale.txt stays FLAT-NAMED because the
      # collector greps flat names from notice paths — a same-named live repo
      # in another namespace suppresses that name's dead-candidate count
      # (superset semantics, accepted). The pair file carries full fidelity.
      # Atomic writes: the 5-min collector may read concurrently.
      stale_tmp=$(mktemp "$STATE_DIR/known-stale.XXXXXX")
      sort -u "$STALE" | cut -d/ -f2 > "$stale_tmp"
      mv "$stale_tmp" "$STATE_DIR/known-stale.txt"
      stale_tmp=$(mktemp "$STATE_DIR/known-stale.XXXXXX")
      sort -u "$STALE" > "$stale_tmp"
      mv "$stale_tmp" "$STATE_DIR/known-stale-pairs.txt"

      org_mirrors=$(awk -F'/' -v u="''${GITHUB_USER,,}" 'tolower($1) != u' "$FJMIRRORS" | wc -l)

      echo "=== Reconcile summary ==="
      echo "forgejo pull mirrors: $total ($org_mirrors in org namespaces, $skipped_out_of_scope out-of-scope skipped)"
      echo "stale names examined: $stale_count"
      echo "upstream deleted (kept as frozen archive): $(wc -l < "$DELETED")"
      cat "$DELETED" | sed 's/^/  archived: /'
      echo "transferred away (kept, owner decision): $(wc -l < "$TRANSFERRED")"
      cat "$TRANSFERRED" | sed 's/^/  transferred: /'

      # Reconcile-outcome metrics (report-only classes must not be journal-only —
      # the phantom-green class this repo keeps fighting). Published ONLY on a
      # completed run: a mid-run death leaves the previous file in place, and
      # the unit-state alert (forgejo-github-sync in system-health) owns that
      # failure mode. Leading comment guarantees every metric line has a
      # preceding newline for gatus's anchored pat() forms.
      {
        echo "# forgejo mirror reconcile metrics"
        echo "forgejo_mirror_reconcile_scrape_errors 0"
        echo "forgejo_mirror_total $total"
        echo "forgejo_mirror_org_mirrors $org_mirrors"
        echo "forgejo_mirror_stale_names $stale_count"
        echo "forgejo_mirror_upstream_deleted_archived $(wc -l < "$DELETED")"
        echo "forgejo_mirror_transferred $(wc -l < "$TRANSFERRED")"
        echo "forgejo_mirror_pending_deletes $(wc -l < "$PENDING")"
        echo "forgejo_mirror_reconcile_last_run_timestamp $(date +%s)"
      } | publish_prom
    '';
  };

  # Converger: PATCHes every pull mirror's sync interval to
  # FORGEJO_TARGET_INTERVAL (default 2h). mirror.DEFAULT_INTERVAL only
  # applies at mirror-CREATION time, so pre-existing mirrors keep their old
  # 8h forever until this pass rewrites them (461 mirrors verified at
  # 8h0m0s live 2026-10-12, one with an empty interval). Idempotent: repos
  # already at the target are counted, never PATCHed — a converged run is
  # ~470 localhost GETs, seconds. Also normalizes the empty-interval
  # mirror (Go duration "" parses to 0 seconds = a PATCH target).
  reintervalScript = pkgs.writeShellApplication {
    name = "forgejo-reinterval-mirrors";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.gawk
    ];
    text = ''
      FORGEJO_URL="${forgejoUrl}"
      FORGEJO_TOKEN="''${FORGEJO_TOKEN:-}"
      TARGET_INTERVAL="''${FORGEJO_TARGET_INTERVAL:-2h}"

      if [[ -z "$FORGEJO_TOKEN" ]]; then
        echo "Error: FORGEJO_TOKEN not set (is forgejo-generate-token.service healthy?)"
        exit 1
      fi

      # Go duration strings ("8h0m0s", "30m0s", "2h", "") → seconds.
      dur_sec() {
        local d=$1 h=0 m=0 s=0
        [[ "$d" =~ ([0-9]+)h ]] && h=''${BASH_REMATCH[1]}
        [[ "$d" =~ ([0-9]+)m ]] && m=''${BASH_REMATCH[1]}
        [[ "$d" =~ ([0-9]+)s ]] && s=''${BASH_REMATCH[1]}
        echo $((10#$h * 3600 + 10#$m * 60 + 10#$s))
      }
      target_sec=$(dur_sec "$TARGET_INTERVAL")
      if [[ "$target_sec" -eq 0 ]]; then
        echo "Error: FORGEJO_TARGET_INTERVAL='$TARGET_INTERVAL' parses to 0 seconds"
        exit 1
      fi

      echo "=== Forgejo mirror re-interval (target: $TARGET_INTERVAL) ==="

      # N-strike de-escalation: one failed PATCH is noise (a transient 5xx),
      # three in a row on the same repo is the signal (the zombie-mirror
      # class: a repo row that says mirror with no mirror record behind it
      # answers 500 forever). Strikes 1-2 warn and the run still succeeds;
      # the 3rd consecutive failure fails the run once (that is the alert);
      # from the 4th on the repo is quarantined: one probe per run, a WARN
      # line, a metric, and the run succeeds. A 200 clears the strikes, so a
      # repaired repo leaves the quarantine by itself. Before this the unit
      # sat permanently failed on one zombie (service-health-check red every
      # cycle, and a manual switch outside deploy.sh exit-4'd on it).
      STRIKE_MAX=3
      STRIKE_DIR="''${FORGEJO_REINTERVAL_STATE_DIR:-''${XDG_STATE_HOME:-$HOME/.local/state}/forgejo-mirror-reinterval}"
      mkdir -p "$STRIKE_DIR"
      # node_exporter textfile dir (sticky 1777): this unit is the ONLY writer
      # of forgejo_mirror_reinterval.prom (mktemp+mv over an own-owned target).
      # Best-effort, like reconcile: a publish problem WARNs, the stale file
      # makes gatus fire, the interval pass itself is never failed by it.
      TEXTFILE_DIR="''${FORGEJO_MIRROR_TEXTFILE_DIR:-/var/lib/prometheus-node-exporter/textfile_collectors}"
      publish_prom() {
        if [[ ! -d "$TEXTFILE_DIR" ]]; then
          echo "  (metrics: textfile dir absent — skipping prom publish)"
          return 0
        fi
        local tmp
        tmp=$(mktemp "$TEXTFILE_DIR/forgejo_mirror_reinterval.XXXXXX") || {
          echo "  warn: mktemp in textfile dir failed"
          return 0
        }
        cat > "$tmp"
        chmod 644 "$tmp"
        mv "$tmp" "$TEXTFILE_DIR/forgejo_mirror_reinterval.prom" 2>/dev/null || {
          echo "  warn: cannot publish forgejo_mirror_reinterval.prom (foreign-owned leftover?)"
          rm -f "$tmp"
        }
      }

      checked=0
      patched=0
      already=0
      failed=0
      loud=0
      quarantined=0
      page=1
      while true; do
        response=$(curl -s -H "Authorization: token $FORGEJO_TOKEN" \
          "$FORGEJO_URL/api/v1/user/repos?limit=50&page=$page")
        # Fail loud on non-array listings (rate limit / auth): the same
        # phantom-green guard as reconcile — without it a failed listing
        # "succeeds" having checked zero mirrors.
        if ! echo "$response" | jq -e 'type == "array"' > /dev/null; then
          echo "Error: Forgejo listing (page $page) did not return an array:"
          echo "$response" | jq -r '.message // tostring' 2>/dev/null | head -3
          exit 1
        fi
        while IFS=$'\t' read -r owner name cur; do
          [[ -z "$owner" ]] && continue
          checked=$((checked + 1))
          if [[ "$(dur_sec "$cur")" -eq "$target_sec" ]]; then
            already=$((already + 1))
            continue
          fi
          code=$(curl -s -o /dev/null -w '%{http_code}' -X PATCH \
            -H "Authorization: token $FORGEJO_TOKEN" \
            -H 'Content-Type: application/json' \
            -d "{\"mirror_interval\":\"$TARGET_INTERVAL\"}" \
            "$FORGEJO_URL/api/v1/repos/$owner/$name")
          if [[ "$code" == "200" ]]; then
            echo "  $owner/$name: '$cur' -> $TARGET_INTERVAL"
            patched=$((patched + 1))
            rm -f "$STRIKE_DIR/''${owner}__''${name}"
          else
            failed=$((failed + 1))
            key="$owner/$name"
            strike_file="$STRIKE_DIR/''${owner}__''${name}"
            strikes=$(cat "$strike_file" 2>/dev/null || echo 0)
            [[ "$strikes" =~ ^[0-9]+$ ]] || strikes=0
            strikes=$((strikes + 1))
            echo "$strikes" > "$strike_file"
            if [[ "$strikes" -lt "$STRIKE_MAX" ]]; then
              echo "  warn: PATCH $key failed (HTTP $code) — retried next run (strike $strikes of $STRIKE_MAX)"
            elif [[ "$strikes" -eq "$STRIKE_MAX" ]]; then
              echo "  ERROR: PATCH $key failed $strikes runs in a row (HTTP $code) — not a transient: a zombie mirror (its row says mirror, the mirror record is missing)? Quarantined from the next run on (metric forgejo_mirror_reinterval_quarantined)"
              loud=$((loud + 1))
            else
              echo "  warn: PATCH $key quarantined: $strikes failed runs in a row (HTTP $code) — one probe per run, metric forgejo_mirror_reinterval_quarantined"
              quarantined=$((quarantined + 1))
            fi
          fi
        done < <(echo "$response" | jq -r '.[] | select(.mirror == true) | "\(.owner.login)\t\(.name)\t\(.mirror_interval // "")"')
        [[ $(echo "$response" | jq 'length') -lt 50 ]] && break
        page=$((page + 1))
      done

      echo "=== Re-interval summary: checked=$checked patched=$patched already-at-target=$already failed=$failed quarantined=$quarantined"
      {
        echo "# forgejo mirror re-interval metrics"
        echo "forgejo_mirror_reinterval_checked $checked"
        echo "forgejo_mirror_reinterval_patched $patched"
        echo "forgejo_mirror_reinterval_failed $failed"
        echo "forgejo_mirror_reinterval_quarantined $quarantined"
        echo "forgejo_mirror_reinterval_loud_failures $loud"
        echo "forgejo_mirror_reinterval_last_run_timestamp $(date +%s)"
      } | publish_prom
      # Fail loud AFTER the full pass, and only on the run that observes the
      # third consecutive failure of one repo: a transient PATCH 5xx must not
      # skip the remaining repos and must not fail the unit. From the fourth
      # failure on the repo is quarantined and the metric carries the signal.
      [[ "$loud" -eq 0 ]]
    '';
  };

  # Avatar parity sync (GitHub -> Forgejo), phase 4 of forgejo-github-sync.
  #
  # WHY: mirror-github creates orgs create-if-missing with {username} only, so
  # every forgejo org wears the default generated avatar while its GitHub twin
  # has the real one. This phase converges the USER + ORG avatars so the
  # mirror instance reads like the GitHub account it backs up.
  #
  # CONTRACT (verified against the deployed swagger.v1.json, Forgejo 15.0.10):
  #   POST /orgs/{org}/avatar  body {"image": base64} -> 204 (orgUpdateAvatar)
  #   POST /user/avatar        body {"image": base64} -> 204 (userUpdateAvatar)
  #   GitHub /user and /user/orgs responses both carry avatar_url.
  #
  # CONVERGENCE: stateless byte-compare — hash the GitHub avatar bytes and the
  # bytes currently served at the forgejo target's avatar_url; skip when equal
  # (forgejo stores uploads verbatim, so run 2 goes quiet; if forgejo ever
  # re-encodes, the worst case is one idempotent re-upload per target per run).
  # No state file, no drift: a manual UI avatar change is re-converged hourly.
  #
  # The USER side overlaps the OIDC flow (oauth2_client.UPDATE_AVATAR=true
  # rewrites the user avatar from the Pocket ID picture claim on every SSO
  # login — same face, different source). OWNER DECISION 2026-10-16: OIDC >
  # GitHub for the user avatar — the default is FORGEJO_AVATAR_SYNC_USER=false
  # (Pocket ID owns it); set =true to opt the user back into GitHub sync.
  # Orgs are unaffected by the flag and are the reason this phase exists.
  avatarSyncScript = pkgs.writeShellApplication {
    name = "forgejo-avatar-sync";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
      pkgs.coreutils
    ];
    text = ghFetchPrelude + ''
      FORGEJO_URL="${forgejoUrl}"
      FORGEJO_TOKEN="''${FORGEJO_TOKEN:-}"
      GITHUB_TOKEN="''${GITHUB_TOKEN:-}"
      GITHUB_USER="''${GITHUB_USER:-unknown}"
      TEXTFILE_DIR="''${FORGEJO_AVATAR_TEXTFILE_DIR:-/var/lib/prometheus-node-exporter/textfile_collectors}"
      # Default false (owner decision 2026-10-16): Pocket ID owns the user
      # avatar via the OIDC picture claim; orgs always sync from GitHub.
      SYNC_USER="''${FORGEJO_AVATAR_SYNC_USER:-false}"

      if [[ -z "$FORGEJO_TOKEN" || -z "$GITHUB_TOKEN" ]]; then
        echo "Error: FORGEJO_TOKEN / GITHUB_TOKEN must both be set"
        exit 1
      fi

      AVATAR_TMP=$(mktemp)
      # The GitHub bytes must survive the forgejo-side compare fetch: the
      # avatar_url GET overwrites AVATAR_TMP before push_avatar reads it
      # (upload-the-old-bytes-back bug, fixture-caught 2026-10-16).
      GH_AVATAR_TMP=$(mktemp)
      ORGS_FILE=$(mktemp)
      trap 'rm -f "$AVATAR_TMP" "$GH_AVATAR_TMP" "$ORGS_FILE"' EXIT

      # Fail loud on non-array listing responses (rate limit, auth failure):
      # the same phantom-green guard as every other GitHub-listing phase.
      gh_list_guard() {
        if ! echo "$1" | jq -e 'type == "array"' > /dev/null; then
          echo "Error: $2 did not return an array:"
          echo "$1" | jq -r '.message // tostring' 2>/dev/null | head -3
          exit 1
        fi
      }

      # $1=url $2=token -> bytes in $AVATAR_TMP. Empty/leftover files are the
      # caller's problem (checked via -s), never this function's.
      fetch_avatar() {
        curl -s -f -L --max-time 60 -H "Authorization: token $2" "$1" -o "$AVATAR_TMP"
      }

      # $1=forgejo api url (the GET url); the avatar POST endpoint is the
      # GET url + /avatar (/api/v1/user -> /api/v1/user/avatar, /api/v1/orgs/
      # <org> -> /api/v1/orgs/<org>/avatar). Bytes in $GH_AVATAR_TMP.
      # base64 -w0 first (NOT jq -Rs on the raw bytes: that embeds them
      # UNENCODED and chokes on binary PNG input); --rawfile then builds the
      # JSON without argv-size limits.
      push_avatar() {
        local api="$1/avatar" code json
        json=$(mktemp)
        base64 -w0 < "$GH_AVATAR_TMP" > "$GH_AVATAR_TMP.b64"
        jq -n --rawfile img "$GH_AVATAR_TMP.b64" '{image: $img}' > "$json"
        rm -f "$GH_AVATAR_TMP.b64"
        code=$(curl -s -o /dev/null -w '%{http_code}' -X POST \
          -H "Authorization: token $FORGEJO_TOKEN" \
          -H 'Content-Type: application/json' \
          --data-binary "@$json" \
          "$api")
        rm -f "$json"
        echo "$code"
      }

      targets=0
      uploaded=0
      in_sync=0
      failed=0
      skipped=0

      # $1=label $2=GitHub avatar_url $3=forgejo api url (GET .avatar_url /
      # POST avatar). Per-target failures WARN and count; the unit fails AFTER
      # the full pass so the next hourly run retries the misses.
      sync_one() {
        local label="$1" gh_url="$2" fj_api="$3"
        local gh_sha="" fj_url="" fj_sha="" code
        targets=$((targets + 1))
        if ! fetch_avatar "$gh_url" "$GITHUB_TOKEN" \
          || [[ ! -s "$AVATAR_TMP" ]] \
          || [[ $(wc -c < "$AVATAR_TMP") -gt 1048576 ]]; then
          echo "  warn: $label: GitHub avatar unavailable (network or >1MiB) — retried next run"
          failed=$((failed + 1))
          return 0
        fi
        gh_sha=$(sha256sum "$AVATAR_TMP" | cut -d' ' -f1) || gh_sha=""
        if [[ -z "$gh_sha" ]]; then
          echo "  warn: $label: hash failed — retried next run"
          failed=$((failed + 1))
          return 0
        fi
        cp "$AVATAR_TMP" "$GH_AVATAR_TMP"
        fj_url=$(curl -s -H "Authorization: token $FORGEJO_TOKEN" "$fj_api" \
          | jq -r '.avatar_url // empty' || true)
        if [[ -z "$fj_url" ]]; then
          # An org with nothing mirrored under it has no local twin (orgs are
          # created create-if-missing by the MIRROR phase, repo by repo) — the
          # avatar POST would 404 and fail the unit every hour for an org
          # that legitimately has nothing here (org:vonArtmann since
          # 2026-10-17, live-404-proven). Distinguish absent-target (skip,
          # converges automatically once a repo under it gets mirrored)
          # from a real push failure.
          local exists
          exists=$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: token $FORGEJO_TOKEN" "$fj_api")
          if [[ "$exists" == "404" ]]; then
            echo "  skip: $label: no local twin (nothing mirrored under it) — avatar converges when one is"
            skipped=$((skipped + 1))
            return 0
          fi
        fi
        if [[ -n "$fj_url" ]] \
          && fetch_avatar "$fj_url" "$FORGEJO_TOKEN" \
          && [[ -s "$AVATAR_TMP" ]]; then
          fj_sha=$(sha256sum "$AVATAR_TMP" | cut -d' ' -f1) || fj_sha=""
          if [[ -n "$fj_sha" && "$fj_sha" == "$gh_sha" ]]; then
            in_sync=$((in_sync + 1))
            return 0
          fi
        fi
        code=$(push_avatar "$fj_api")
        if [[ "$code" == "204" ]]; then
          echo "  $label: avatar updated"
          uploaded=$((uploaded + 1))
        else
          echo "  warn: $label: avatar POST failed (HTTP $code) — retried next run"
          failed=$((failed + 1))
        fi
        return 0
      }

      publish_metrics() {
        if [[ ! -d "$TEXTFILE_DIR" ]]; then
          return 0
        fi
        local tmp
        tmp=$(mktemp "$TEXTFILE_DIR/forgejo_avatar_sync.XXXXXX") || return 0
        {
          echo "# TYPE forgejo_avatar_targets gauge"
          echo "forgejo_avatar_targets $targets"
          echo "# TYPE forgejo_avatar_uploaded gauge"
          echo "forgejo_avatar_uploaded $uploaded"
          echo "# TYPE forgejo_avatar_in_sync gauge"
          echo "forgejo_avatar_in_sync $in_sync"
          echo "# TYPE forgejo_avatar_failed gauge"
          echo "forgejo_avatar_failed $failed"
          echo "# TYPE forgejo_avatar_skipped gauge"
          echo "forgejo_avatar_skipped $skipped"
          echo "forgejo_avatar_last_run_timestamp_seconds $(date +%s)"
        } > "$tmp"
        chmod 644 "$tmp"
        mv "$tmp" "$TEXTFILE_DIR/forgejo_avatar_sync.prom" 2>/dev/null || {
          echo "  warn: cannot publish forgejo_avatar_sync.prom (foreign-owned leftover?)"
          rm -f "$tmp"
        }
      }

      echo "=== Forgejo avatar sync (GitHub -> Forgejo) ==="

      # Orgs come straight from the GitHub org listing — each entry already
      # carries avatar_url, no per-org GitHub GET needed.
      page=1
      while true; do
        response=$(gh_fetch "https://api.github.com/user/orgs?per_page=100&page=$page")
        gh_list_guard "$response" "GitHub org listing (page $page)"
        echo "$response" | jq -r '.[] | "\(.login)|\(.avatar_url // "")"' >> "$ORGS_FILE"
        [[ $(echo "$response" | jq 'length') -lt 100 ]] && break
        page=$((page + 1))
      done
      sort -u -o "$ORGS_FILE" "$ORGS_FILE"

      while IFS='|' read -r org org_gh_url; do
        [[ -z "$org" || -z "$org_gh_url" ]] && continue
        sync_one "org:$org" "$org_gh_url" "$FORGEJO_URL/api/v1/orgs/$org"
      done < "$ORGS_FILE"

      if [[ "$SYNC_USER" == "false" || "$SYNC_USER" == "0" || "$SYNC_USER" == "no" ]]; then
        echo "User avatar sync skipped (FORGEJO_AVATAR_SYNC_USER=$SYNC_USER) — OIDC (Pocket ID) owns it"
      else
        response=$(gh_fetch "https://api.github.com/user") || response=""
        USER_URL=$(echo "$response" | jq -r '.avatar_url // empty' || true)
        if [[ -z "$USER_URL" ]]; then
          echo "  warn: GitHub /user listing failed: $(echo "$response" | jq -r '.message // "unknown"' 2>/dev/null | head -1) — orgs already synced; retried next run"
          failed=$((failed + 1))
        else
          sync_one "user:$GITHUB_USER" "$USER_URL" "$FORGEJO_URL/api/v1/user"
        fi
      fi

      echo "=== Avatar sync summary: targets=$targets updated=$uploaded in-sync=$in_sync failed=$failed skipped=$skipped"
      publish_metrics
      # Fail loud AFTER the full pass (reinterval doctrine): the next hourly
      # timer run retries the misses.
      [[ "$failed" -eq 0 ]]
    '';
  };

  mirrorStarredScript = pkgs.writeShellApplication {
    name = "forgejo-mirror-starred";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
      pkgs.gh
      pkgs.coreutils
    ];
    text = ghFetchPrelude + ''
      STARRED_FILE=$(mktemp)
      trap 'rm -f "$STARRED_FILE"' EXIT

      FORGEJO_URL="${forgejoUrl}"
      FORGEJO_TOKEN="''${FORGEJO_TOKEN:-}"
      GITHUB_TOKEN="''${GITHUB_TOKEN:-}"
      GITHUB_USER="''${GITHUB_USER:-$(gh api user -q .login 2>/dev/null || echo "")}"
      FORGEJO_ORG="starred"

      if [[ -z "$FORGEJO_TOKEN" ]]; then
        echo "Error: FORGEJO_TOKEN not set"
        exit 1
      fi

      if [[ -z "$GITHUB_TOKEN" ]]; then
        echo "Error: GITHUB_TOKEN not set"
        exit 1
      fi

      curl -s -o /dev/null -w "%{http_code}" \
        -H "Authorization: token $FORGEJO_TOKEN" \
        "$FORGEJO_URL/api/v1/orgs/$FORGEJO_ORG" | grep -q "200" || {
        echo "Creating organization: $FORGEJO_ORG"
        curl -s -X POST \
          -H "Authorization: token $FORGEJO_TOKEN" \
          -H "Content-Type: application/json" \
          "$FORGEJO_URL/api/v1/orgs" \
          -d "{\"username\":\"$FORGEJO_ORG\",\"full_name\":\"Starred Repositories\"}"
      }

      echo "Fetching starred repositories..."

      page=1
      while true; do
        response=$(gh_fetch "https://api.github.com/users/$GITHUB_USER/starred?per_page=100&page=$page")
        echo "$response" | jq -r '.[] | "\(.full_name)|\(.clone_url)|\(.description // "")"' >> "$STARRED_FILE"
        [[ $(echo "$response" | jq 'length') -lt 100 ]] && break
        page=$((page + 1))
      done

      while IFS='|' read -r full_name clone_url description; do
        [[ -z "$full_name" ]] && continue
        name=$(echo "$full_name" | tr '/' '-')

        existing=$(curl -s -o /dev/null -w "%{http_code}" \
          -H "Authorization: token $FORGEJO_TOKEN" \
          "$FORGEJO_URL/api/v1/repos/$FORGEJO_ORG/$name")

        if [[ "$existing" == "200" ]]; then
          echo "✓ Already mirrored: $name"
          continue
        fi

        echo "→ Mirroring: $full_name"

        curl -s -X POST \
          -H "Authorization: token $FORGEJO_TOKEN" \
          -H "Content-Type: application/json" \
          "$FORGEJO_URL/api/v1/repos/migrate" \
          -d "$(jq -n \
            --arg name "$name" \
            --arg clone_url "$clone_url" \
            --arg description "$description" \
            --arg org "$FORGEJO_ORG" \
            '{
              clone_addr: $clone_url,
              repo_name: $name,
              org: $org,
              private: false,
              description: $description,
              mirror: true,
              wiki: true,
              labels: true,
              issues: true,
              pull_requests: true,
              releases: true,
              milestones: true,
              service: "git"
            }')"
      done < "$STARRED_FILE"

      echo "✓ Done!"
    '';
  };

  # Outbound GitHub push mirrors for CANONICAL (native, non-mirror) repos
  # (staged-primary plan M05). The 2026-09-18 audit proved the OLD push
  # mirror code never worked: the POST omitted the mandatory `interval`
  # field and forgejo's time.ParseDuration("") 400'd on all 18 attempts
  # ever journaled. This rebuild always sends interval:"8h" (schema
  # verified against the deployed v15.0.8 swagger: remote_address /
  # remote_username / remote_password / interval / sync_on_commit).
  #
  # Clobber guard: REFUSES any repo where mirror==true — a push mirror on
  # a PULL mirror is incoherent (the next pull overwrites forgejo-side
  # commits). Canonical repos must be flipped native first
  # (forgejo-flip-repo / forgejo-flip@<name>.service).
  #
  # Auth: the GitHub PAT is stored by forgejo as the push remote's
  # credential — the same secret forgejo already holds for pull
  # migrations. Wired as phase 3 of forgejo-github-sync behind
  # services.forgejo.canonicalRepos (default [] = this script never runs).
  #
  # Discovery (FORGEJO_AUTO_PUSH_MIRRORS=1, services.forgejo.autoPushMirrors):
  # the hand-maintained list is the drift class of 2026-12-02 — three repos
  # went forgejo-native by push-to-create with a GitHub twin and nobody
  # listed them, so their GitHub side went stale for 8 days while forgejo
  # looked healthy. After the list pass the script walks every native repo
  # of the primary user and attaches a push mirror to each one that has a
  # GitHub twin and no push mirror yet. "Twin" must be PROVEN by shared
  # history (one side's default-branch head is an object the other side
  # has): a same-named GitHub repo with no commit in common is refused and
  # reported, never pushed to — a push mirror force-pushes, so attaching
  # one to an unrelated repo would destroy it.
  pushMirrorScript = pkgs.writeShellApplication {
    name = "forgejo-push-mirror";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
      pkgs.coreutils
    ];
    text = netRetryPrelude + ''
      FORGEJO_URL="${forgejoUrl}"
      FORGEJO_OWNER="${primaryUser}"
      FORGEJO_TOKEN="''${FORGEJO_TOKEN:-}"
      GITHUB_TOKEN="''${GITHUB_TOKEN:-}"
      GITHUB_USER="''${GITHUB_USER:-}"
      GITHUB_API="''${FORGEJO_GITHUB_API:-https://api.github.com}"
      REPOS="''${FORGEJO_CANONICAL_REPOS:-}"
      AUTO="''${FORGEJO_AUTO_PUSH_MIRRORS:-0}"
      FAILED=0

      if [[ -z "$FORGEJO_TOKEN" || -z "$GITHUB_TOKEN" || -z "$GITHUB_USER" ]]; then
        echo "Error: FORGEJO_TOKEN / GITHUB_TOKEN / GITHUB_USER must all be set" >&2
        exit 1
      fi
      if [[ -z "$REPOS" && "$AUTO" != "1" ]]; then
        echo "forgejo-push-mirror: canonicalRepos empty — nothing to do"
        exit 0
      fi

      fj_get() { curl -sf --compressed -H "Authorization: token $FORGEJO_TOKEN" "$@"; }
      fj_code() { curl -s -o /dev/null -w "%{http_code}" -H "Authorization: token $FORGEJO_TOKEN" "$@"; }
      # GitHub GETs ride net_retry (netRetryPrelude): a transport failure is
      # final only after its backoff, -f's HTTP error (exit 22) at once.
      gh_get() {
        local url="$1"
        net_retry "GitHub API GET $url" curl -sfS --compressed --connect-timeout 15 --max-time 120 \
          -H "Authorization: token $GITHUB_TOKEN" "$url"
      }
      gh_code() {
        local url="$1"
        net_retry "GitHub API GET $url" curl -sS -o /dev/null -w "%{http_code}" --connect-timeout 15 --max-time 120 \
          -H "Authorization: token $GITHUB_TOKEN" "$url"
      }

      # Attaches the GitHub push mirror for one repo name owned by the
      # primary user. Prints the outcome; returns 1 when the POST failed.
      attach() {
        local name="$1" why="$2" code
        code=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
          -H "Authorization: token $FORGEJO_TOKEN" \
          -H "Content-Type: application/json" \
          "$FORGEJO_URL/api/v1/repos/$FORGEJO_OWNER/$name/push_mirrors" \
          -d "$(jq -n \
            --arg remote "https://github.com/$GITHUB_USER/$name.git" \
            --arg username "$GITHUB_USER" \
            --arg password "$GITHUB_TOKEN" \
            '{remote_address: $remote, remote_username: $username, remote_password: $password, interval: "8h", sync_on_commit: true}')")
        if [[ "$code" == "200" || "$code" == "201" ]]; then
          echo "✓ $name: push mirror attached ($why; interval 8h, sync_on_commit)"
          return 0
        fi
        echo "✗ $name: push mirror POST failed (HTTP $code)" >&2
        return 1
      }

      # Head commit of a repo's default branch: "<fj|gh> <owner> <name>".
      # dead-guard-ok on both captures: every caller runs this function as the
      # left operand of `||` (`fhead=$(default_head …) || fhead=""`), and
      # errexit is ignored inside a function called there (proven with bash
      # 2026-12-07: the guard fires, the caller's `||` branch runs) — a
      # failed jq leaves $branch empty and the [[ -n ]] test below IS the
      # failure path.
      default_head() {
        local side="$1" owner="$2" name="$3" repo branch
        if [[ "$side" == "fj" ]]; then
          repo=$(fj_get "$FORGEJO_URL/api/v1/repos/$owner/$name") || return 1
          branch=$(jq -r '.default_branch // empty' <<< "$repo") # dead-guard-ok
          [[ -n "$branch" ]] || return 1
          fj_get "$FORGEJO_URL/api/v1/repos/$owner/$name/branches/$branch" | jq -r '.commit.id // empty'
        else
          repo=$(gh_get "$GITHUB_API/repos/$owner/$name") || return 1
          branch=$(jq -r '.default_branch // empty' <<< "$repo") # dead-guard-ok
          [[ -n "$branch" ]] || return 1
          gh_get "$GITHUB_API/repos/$owner/$name/git/ref/heads/$branch" | jq -r '.object.sha // empty'
        fi
      }

      if [[ -n "$REPOS" ]]; then
        read -r -a repos <<< "$REPOS"
        for name in "''${repos[@]}"; do
          repo=$(fj_get "$FORGEJO_URL/api/v1/repos/$FORGEJO_OWNER/$name") || {
            echo "✗ $name: not found on forgejo (canonicalRepos drift? create it natively or flip it)" >&2
            FAILED=1
            continue
          }
          if [[ "$(jq -r '.mirror' <<< "$repo")" == "true" ]]; then
            echo "✗ $name: still a PULL mirror — refusing (flip first: sudo systemctl start forgejo-flip@$name.service)" >&2
            FAILED=1
            continue
          fi
          existing=$(fj_get "$FORGEJO_URL/api/v1/repos/$FORGEJO_OWNER/$name/push_mirrors" | jq 'length') || existing=0
          if [[ "$existing" != "0" ]]; then
            echo "✓ $name: push mirror already attached"
            continue
          fi
          attach "$name" "canonicalRepos" || FAILED=1
        done
      fi

      if [[ "$AUTO" == "1" ]]; then
        echo "forgejo-push-mirror: discovering native repos without a push mirror"
        page=1
        while :; do
          listing=$(fj_get "$FORGEJO_URL/api/v1/repos/search?limit=50&page=$page&private=true") || {
            echo "✗ discovery: repo search page $page failed" >&2
            FAILED=1
            break
          }
          unreachable=0
          while IFS= read -r name; do
            [[ -n "$name" ]] || continue
            pms=$(fj_get "$FORGEJO_URL/api/v1/repos/$FORGEJO_OWNER/$name/push_mirrors" | jq 'length') || pms=0
            if [[ "$pms" != "0" ]]; then
              continue
            fi
            # An unreachable GitHub is NOT "no twin": a blip here would
            # silently skip the attach for this run. Fail the run instead.
            if ! code=$(gh_code "$GITHUB_API/repos/$GITHUB_USER/$name"); then
              echo "✗ discovery: GitHub unreachable — stopping here, nothing attached for the rest of this run" >&2
              FAILED=1
              unreachable=1
              break
            fi
            if [[ "$code" != "200" ]]; then
              echo "· $name: native, no GitHub twin — forgejo-only, nothing to forward"
              continue
            fi
            fhead=$(default_head fj "$FORGEJO_OWNER" "$name") || fhead=""
            ghead=$(default_head gh "$GITHUB_USER" "$name") || ghead=""
            verdict="no shared history"
            if [[ -n "$fhead" && -n "$ghead" ]]; then
              if [[ "$fhead" == "$ghead" ]]; then
                verdict="same default-branch head"
              elif [[ "$(fj_code "$FORGEJO_URL/api/v1/repos/$FORGEJO_OWNER/$name/git/commits/$ghead")" == "200" ]]; then
                verdict="forgejo holds the GitHub head (forgejo ahead)"
              elif [[ "$(gh_code "$GITHUB_API/repos/$GITHUB_USER/$name/git/commits/$fhead")" == "200" ]]; then
                verdict="GitHub holds the forgejo head (GitHub ahead)"
              fi
            fi
            if [[ "$verdict" == "no shared history" ]]; then
              echo "✗ $name: GitHub twin shares no commit with the forgejo repo — NOT attaching a push mirror (it force-pushes; resolve by hand)" >&2
              continue
            fi
            attach "$name" "discovered: $verdict" || FAILED=1
          done < <(jq -r \
            --arg owner "$FORGEJO_OWNER" \
            '.data[]
              | select(
                  .mirror == false
                  and .fork == false
                  and .empty == false
                  and .archived == false
                  and .owner.login == $owner)
              | .name' <<< "$listing")
          if [[ "$unreachable" == 1 ]]; then
            break
          fi
          if [[ "$(jq '.data | length' <<< "$listing")" -lt 50 ]]; then
            break
          fi
          page=$((page + 1))
        done
      fi

      exit "$FAILED"
    '';
  };

  # GitHub -> Forgejo back-pull for NATIVE repos that carry a GitHub push
  # mirror (2026-12-02, "sync in both directions").
  #
  # WHY THIS EXISTS: a forgejo push mirror is one-way and force-pushes, so
  # on a native repo every commit that lands on GitHub FIRST (a clone whose
  # origin is still GitHub, a web edit, a merged dependabot PR) is invisible
  # to forgejo until the next push-mirror tick DELETES it. The forgejo->github
  # direction had 26 in-sync repos on 2026-12-02; the reverse direction had
  # no mechanism at all.
  #
  # Contract, per native repo with a github.com push mirror:
  #   - branch heads equal on both sides            -> nothing to do
  #   - GitHub head is a DESCENDANT of forgejo's    -> fast-forward forgejo
  #                                                    (non-forced git push)
  #   - forgejo head is a descendant of GitHub's    -> forgejo ahead: trigger
  #                                                    the push mirror now
  #   - neither (diverged)                          -> REPORT, exit 1, no write
  #   - branch exists only on GitHub                -> REPORT only (creating
  #                                                    it would resurrect every
  #                                                    branch deleted on forgejo)
  # Never force-pushes, never deletes a ref, never touches pull mirrors or
  # repos without a GitHub push mirror. The residual window is the time
  # between a GitHub-side push and the next run (timer: 10 min) during which
  # a forgejo-side commit's sync_on_commit push can still overwrite it.
  backPullScript = pkgs.writeShellApplication {
    name = "forgejo-back-pull";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
      pkgs.gitMinimal
      pkgs.coreutils
      pkgs.gawk
    ];
    text = netRetryPrelude + ''
      FORGEJO_URL="${forgejoUrl}"
      FORGEJO_OWNER="${primaryUser}"
      FORGEJO_TOKEN="''${FORGEJO_TOKEN:-}"
      GITHUB_TOKEN="''${GITHUB_TOKEN:-}"
      GITHUB_HOST="''${FORGEJO_BACKPULL_GITHUB_HOST:-github.com}"
      CACHE_DIR="''${FORGEJO_BACKPULL_CACHE:-$HOME/.cache/forgejo-back-pull}"
      DRY_RUN="''${FORGEJO_BACKPULL_DRY_RUN:-0}"

      if [[ -z "$FORGEJO_TOKEN" || -z "$GITHUB_TOKEN" ]]; then
        echo "Error: FORGEJO_TOKEN / GITHUB_TOKEN must both be set" >&2
        exit 1
      fi

      # Credentials travel as git config from the ENVIRONMENT (never in a
      # URL, a remote config or argv). Global/system gitconfig is dropped:
      # an insteadOf rewrite in the user's config would redirect these
      # transfers.
      b64() { printf '%s' "$1" | base64 | tr -d '\n'; }
      export GIT_CONFIG_GLOBAL=/dev/null
      export GIT_CONFIG_SYSTEM=/dev/null
      export GIT_CONFIG_NOSYSTEM=1
      export GIT_TERMINAL_PROMPT=0
      export GIT_CONFIG_COUNT=2
      export GIT_CONFIG_KEY_0="http.https://$GITHUB_HOST/.extraheader"
      GIT_CONFIG_VALUE_0="AUTHORIZATION: basic $(b64 "x-access-token:$GITHUB_TOKEN")"
      export GIT_CONFIG_VALUE_0
      export GIT_CONFIG_KEY_1="http.$FORGEJO_URL/.extraheader"
      GIT_CONFIG_VALUE_1="AUTHORIZATION: basic $(b64 "$FORGEJO_OWNER:$FORGEJO_TOKEN")"
      export GIT_CONFIG_VALUE_1

      fj_get() { curl -sf --compressed -H "Authorization: token $FORGEJO_TOKEN" "$@"; }

      mkdir -p "$CACHE_DIR"
      NATIVE=$(mktemp)
      trap 'rm -f "$NATIVE"' EXIT

      page=1
      while :; do
        listing=$(fj_get "$FORGEJO_URL/api/v1/repos/search?limit=50&page=$page&private=true") || {
          echo "✗ repo search page $page failed — aborting (nothing was written)" >&2
          exit 1
        }
        jq -r \
          --arg owner "$FORGEJO_OWNER" \
          '.data[]
            | select(
                .mirror == false
                and .fork == false
                and .empty == false
                and .archived == false
                and .owner.login == $owner)
            | .name' <<< "$listing" >> "$NATIVE"
        if [[ "$(jq '.data | length' <<< "$listing")" -lt 50 ]]; then
          break
        fi
        page=$((page + 1))
      done

      connected=0 in_sync=0 pulled=0 ahead=0 diverged=0 gh_only=0
      FAILED=0

      while IFS= read -r name; do
        [[ -n "$name" ]] || continue
        full="$FORGEJO_OWNER/$name"
        remote=$(fj_get "$FORGEJO_URL/api/v1/repos/$full/push_mirrors" \
          | jq -r --arg prefix "https://$GITHUB_HOST/" \
              '[.[] | select(.remote_address | startswith($prefix)) | .remote_address] | first // empty') || remote=""
        [[ -n "$remote" ]] || continue
        connected=$((connected + 1))
        rel="''${remote#https://"$GITHUB_HOST"/}"
        rel="''${rel%.git}"
        gh_repo="https://$GITHUB_HOST/$rel.git"

        if ! fj_refs=$(timeout 90 git ls-remote --heads "$FORGEJO_URL/$full.git"); then
          echo "✗ $full: forgejo ref listing failed" >&2
          FAILED=1
          continue
        fi
        # Transport failures (name not resolved, TLS, timeout) are retried by
        # net_retry first; what surfaces here is final (backoff spent, or
        # git said why: auth refused, repository gone).
        if ! gh_refs=$(net_retry "GitHub ref listing $rel" timeout 90 git ls-remote --heads "$gh_repo"); then
          echo "✗ $full: GitHub ref listing failed ($rel)" >&2
          FAILED=1
          continue
        fi

        drift=()
        while read -r fsha ref; do
          branch="''${ref#refs/heads/}"
          # dead-guard-ok: awk exits 0 with NO output when the ref is absent
          # on GitHub — the forgejo-only branch the guard below skips. A
          # FAILED awk must abort the script instead: `|| true` would leave
          # $gsha empty for every branch and the whole report would read
          # "in sync" (false green).
          gsha=$(awk -v r="$ref" '$2 == r { print $1; exit }' <<< "$gh_refs") # dead-guard-ok
          [[ -n "$gsha" ]] || continue
          [[ "$gsha" == "$fsha" ]] && continue
          drift+=("$branch")
        done < <(sort -k2 <<< "$fj_refs")
        only_gh=$(awk 'NR == FNR { f[$2] = 1; next } ($2 in f) || $2 !~ /^refs\/heads\// { next } { n++ } END { print n + 0 }' \
          <(printf '%s\n' "$fj_refs") <(printf '%s\n' "$gh_refs"))
        gh_only=$((gh_only + only_gh))
        if [[ ''${#drift[@]} -eq 0 ]]; then
          in_sync=$((in_sync + 1))
          [[ "$only_gh" -eq 0 ]] || echo "· $full: in sync; $only_gh branch(es) exist only on GitHub (report only)"
          continue
        fi

        cache="$CACHE_DIR/''${full//\//__}.git"
        [[ -d "$cache" ]] || git init --bare -q "$cache"
        if ! git -C "$cache" fetch -q --prune "$FORGEJO_URL/$full.git" '+refs/heads/*:refs/remotes/fj/*' \
          || ! net_retry "GitHub fetch $rel" git -C "$cache" fetch -q --prune "$gh_repo" '+refs/heads/*:refs/remotes/gh/*'; then
          echo "✗ $full: fetch into the sync cache failed — repo skipped, nothing written" >&2
          FAILED=1
          continue
        fi

        for branch in "''${drift[@]}"; do
          fhead=$(git -C "$cache" rev-parse --verify -q "refs/remotes/fj/$branch") || continue
          ghead=$(git -C "$cache" rev-parse --verify -q "refs/remotes/gh/$branch") || continue
          if git -C "$cache" merge-base --is-ancestor "$fhead" "$ghead"; then
            if [[ "$DRY_RUN" == "1" ]]; then
              echo "→ $full: $branch is behind GitHub by a fast-forward — dry run, not pushed"
              continue
            fi
            if git -C "$cache" push -q "$FORGEJO_URL/$full.git" "$ghead:refs/heads/$branch"; then
              echo "✓ $full: fast-forwarded $branch from GitHub (''${ghead:0:10})"
              pulled=$((pulled + 1))
            else
              echo "✗ $full: forgejo rejected the fast-forward of $branch (branch moved or protected)" >&2
              FAILED=1
            fi
          elif git -C "$cache" merge-base --is-ancestor "$ghead" "$fhead"; then
            ahead=$((ahead + 1))
            curl -s -o /dev/null -X POST -H "Authorization: token $FORGEJO_TOKEN" \
              "$FORGEJO_URL/api/v1/repos/$full/push_mirrors-sync" || true
            echo "→ $full: $branch is ahead of GitHub — push-mirror sync triggered"
          else
            diverged=$((diverged + 1))
            echo "✗ $full: $branch DIVERGED (forgejo ''${fhead:0:10} and GitHub ''${ghead:0:10} share no line) — not touching it; reconcile by hand" >&2
            FAILED=1
          fi
        done
      done < "$NATIVE"

      echo "forgejo-back-pull: $connected GitHub-connected native repo(s): $in_sync in sync, $pulled branch(es) fast-forwarded from GitHub, $ahead ahead of GitHub (push sync triggered), $diverged diverged, $gh_only GitHub-only branch(es) (report only)"
      exit "$FAILED"
    '';
  };

  # Stale git lock files in forgejo's bare repos (2026-12-02).
  #
  # WHY THIS EXISTS: an interrupted or concurrent git process leaves
  # objects/info/commit-graph(.lock|s/commit-graph-chain.lock) behind, and
  # from then on EVERY mirror sync of that repo dies with "Unable to create
  # ... .lock: File exists". Forgejo then runs its broken-refs prune without
  # the fetch's credential helper and reports the sync SUCCESSFUL (v15.0.10,
  # runbook "FALSIFIED + ROOT-CAUSED 2026-11-24") — the mirror is silently
  # stale with the notice table as the only signal. Four locks aged 10 days
  # to 4 months were live on 2026-12-02 (golangci-lint, DynamicMinecraftNetwork,
  # terraform-diagrams-aggregator, auto-deduplicate); the runbook's fix was
  # "one owner sudo line" per lock.
  #
  # A lock is stale when its mtime is older than FORGEJO_LOCK_MIN_AGE_MIN
  # (360: a commit-graph write takes seconds even on a 3 GB repo) AND no git
  # process references that repository. Anything younger is left alone.
  lockCleanScript = pkgs.writeShellApplication {
    name = "forgejo-commit-graph-lock-clean";
    runtimeInputs = [
      pkgs.findutils
      pkgs.coreutils
      pkgs.procps
    ];
    text = ''
      REPO_ROOT="''${FORGEJO_REPO_ROOT:-${stateDir}/repositories}"
      MIN_AGE_MIN="''${FORGEJO_LOCK_MIN_AGE_MIN:-360}"
      removed=0 skipped=0

      [[ -d "$REPO_ROOT" ]] || { echo "forgejo-commit-graph-lock-clean: $REPO_ROOT missing — nothing to do"; exit 0; }
      while IFS= read -r -d "" lock; do
        # <repo>.git/objects/info/... -> the repository root
        repo_dir="''${lock%%/objects/info/*}"
        if pgrep -f -- "''${repo_dir}" > /dev/null; then
          skipped=$((skipped + 1))
          echo "· lock in use, left alone: $lock"
          continue
        fi
        if rm -f -- "$lock"; then
          removed=$((removed + 1))
          echo "✓ removed stale lock: $lock"
        else
          echo "✗ could not remove: $lock" >&2
        fi
      done < <(find "$REPO_ROOT" -type f -name '*.lock' \
        \( -path '*/objects/info/*.lock' -o -path '*/objects/info/*/*.lock' \) \
        -mmin +"$MIN_AGE_MIN" -print0 2>/dev/null)

      echo "forgejo-commit-graph-lock-clean: removed $removed stale lock(s), $skipped in use"
    '';
  };

  # Convert a disposable PULL mirror into a NATIVE canonical repo with a
  # one-time FULL import (issues/PRs/labels/milestones/releases/wiki/LFS),
  # then attach the GitHub push mirror (staged-primary plan M06).
  #
  # Safety model:
  # - The mirror is disposable BY DEFINITION (a byte-copy of GitHub):
  #   deleting it loses nothing GitHub does not still have.
  # - Refuses anything that is not a pull mirror — a native repo would be
  #   PRIMARY data, and the plan guardrail "no repository DELETE outside
  #   forgejo-flip-repo" applies to this script too.
  # - Refuses names with a pending reconcile verdict (rename in flight).
  # - On migrate failure AFTER the delete: the repo is gone on forgejo;
  #   recovery = re-run this script, or forgejo-mirror-github recreates
  #   the mirror. GitHub never lost anything.
  # - A migrate that SUCCEEDS but lands wrong (e.g. the 2026-10-16
  #   eventcatalog-hub flip whose payload said service "git" and
  #   silently skipped issue/PR import) is NOT re-runnable: the repo
  #   is now native and the guard above refuses. Recovery = confirm
  #   GitHub still holds the missing data, delete the native repo via
  #   the API, let forgejo-mirror-github recreate the mirror, re-flip.
  #
  # Operator paths: `sudo systemctl start forgejo-flip@<name>.service`
  # (env + onFailure wired), `forgejo-flip-check@<name>` for the dry-run
  # twin, or the PATH binary with the sync unit's env for fixture tests.
  releaseShadowScript = pkgs.writeShellApplication {
    name = "forgejo-release-shadow";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
      pkgs.coreutils
      pkgs.gnused
    ];
    text = ''
      # Copy a Forgejo release (assets + notes) to the public GitHub mirror
      # (staged-primary plan: Forgejo releases, GitHub stays the public
      # download surface for proxy.golang.org / Homebrew / clones).
      #
      # Called by each canonical repo's Forgejo Actions release workflow:
      #   FORGEJO_URL/FORGEJO_OWNER/FORGEJO_REPO identify the primary
      #   release; GITHUB_OWNER/GITHUB_REPO the shadow target;
      #   FORGEJO_TOKEN is the Forgejo API token (secrets.GITHUB_TOKEN in
      #   Forgejo Actions), GITHUB_TOKEN the GitHub PAT
      #   (RELEASE_SHADOW_GITHUB_TOKEN). An empty GITHUB_TOKEN exits 0 —
      #   the shadow is opt-in per runner env, never a release blocker.
      # Idempotent: an existing GitHub release with >= the Forgejo asset
      # count is treated as already mirrored; a deficient one is refused
      # loudly (manual heal — silently appending to a half-uploaded
      # release invites duplicate assets).
      FORGEJO_URL="''${FORGEJO_URL:-https://forgejo.home.lan}"
      FORGEJO_OWNER="''${FORGEJO_OWNER:-lars}"
      FORGEJO_REPO="''${FORGEJO_REPO:-}"
      FORGEJO_TAG="''${FORGEJO_TAG:-}"
      FORGEJO_TOKEN="''${FORGEJO_TOKEN:-}"
      GITHUB_TOKEN="''${GITHUB_TOKEN:-}"
      GITHUB_OWNER="''${GITHUB_OWNER:-}"
      GITHUB_REPO="''${GITHUB_REPO:-}"

      if [ -z "$GITHUB_TOKEN" ]; then
        echo "forgejo-release-shadow: GITHUB_TOKEN empty — shadow disabled, skipping"
        exit 0
      fi
      if [ -z "$FORGEJO_TOKEN" ] || [ -z "$FORGEJO_REPO" ] || [ -z "$GITHUB_OWNER" ] || [ -z "$GITHUB_REPO" ]; then
        echo "Error: FORGEJO_TOKEN / FORGEJO_REPO / GITHUB_OWNER / GITHUB_REPO must all be set" >&2
        exit 1
      fi

      if [ -z "$FORGEJO_TAG" ]; then
        # curl -f exit 22 on a missing latest release must fall into the
        # guard below, not kill the script via set -e (hence || true).
        FORGEJO_TAG=$(curl -sf --compressed \
          -H "Authorization: token $FORGEJO_TOKEN" \
          "$FORGEJO_URL/api/v1/repos/$FORGEJO_OWNER/$FORGEJO_REPO/releases/latest" \
          | jq -r '.tag_name // empty' || true)
        if [ -z "$FORGEJO_TAG" ]; then
          echo "Error: no latest release on forgejo for $FORGEJO_OWNER/$FORGEJO_REPO (and FORGEJO_TAG unset)" >&2
          exit 1
        fi
      fi
      echo "forgejo-release-shadow: $FORGEJO_OWNER/$FORGEJO_REPO@$FORGEJO_TAG -> $GITHUB_OWNER/$GITHUB_REPO"

      forgejo_release=$(curl -sf --compressed \
        -H "Authorization: token $FORGEJO_TOKEN" \
        "$FORGEJO_URL/api/v1/repos/$FORGEJO_OWNER/$FORGEJO_REPO/releases/tags/$FORGEJO_TAG") || {
        echo "Error: forgejo release $FORGEJO_TAG not found" >&2
        exit 1
      }
      notes=$(printf '%s' "$forgejo_release" | jq -r '.body // ""')
      title=$(printf '%s' "$forgejo_release" | jq -r '.name // .tag_name')
      assets=$(printf '%s' "$forgejo_release" | jq -r '.assets[]?.browser_download_url // empty')
      asset_count=$(printf '%s\n' "$assets" | grep -c . || true)

      github_code=$(curl -s -o /dev/null -w "%{http_code}" \
        -H "Authorization: Bearer $GITHUB_TOKEN" \
        "https://api.github.com/repos/$GITHUB_OWNER/$GITHUB_REPO/releases/tags/$FORGEJO_TAG")
      if [ "$github_code" = "200" ]; then
        gh_assets=$(curl -sf \
          -H "Authorization: Bearer $GITHUB_TOKEN" \
          "https://api.github.com/repos/$GITHUB_OWNER/$GITHUB_REPO/releases/tags/$FORGEJO_TAG" \
          | jq '[.assets[]?] | length')
        if [ "''${gh_assets:-0}" -ge "$asset_count" ]; then
          echo "✓ release $FORGEJO_TAG already mirrored ($gh_assets assets)"
          exit 0
        fi
        echo "Error: github release $FORGEJO_TAG exists with $gh_assets assets < forgejo $asset_count — heal manually" >&2
        exit 1
      fi

      payload=$(jq -n --arg tag "$FORGEJO_TAG" --arg name "$title" --arg body "$notes" \
        '{tag_name: $tag, name: $name, body: $body, draft: false}')
      created=$(curl -sf -X POST \
        -H "Authorization: Bearer $GITHUB_TOKEN" \
        -H "Content-Type: application/json" \
        "https://api.github.com/repos/$GITHUB_OWNER/$GITHUB_REPO/releases" \
        -d "$payload") || {
        echo "Error: github release create failed for $FORGEJO_TAG (does the tag exist on github? push tags first)" >&2
        exit 1
      }
      upload_url=$(printf '%s' "$created" | jq -r '.upload_url')
      # Strip the "{?name}" template suffix; bash expansion avoids the
      # sed BRE brace-parsing pitfall on that suffix.
      upload_url="''${upload_url%%\{*}"

      tmp=$(mktemp)
      trap 'rm -f "$tmp"' EXIT
      FAILED=0
      uploaded=0
      for url in $assets; do
        filename=$(printf '%s' "$url" | sed 's|.*/||')
        curl -sfL -H "Authorization: token $FORGEJO_TOKEN" -o "$tmp" "$url" || {
          echo "✗ $filename: forgejo download failed" >&2
          FAILED=1
          continue
        }
        code=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
          -H "Authorization: Bearer $GITHUB_TOKEN" \
          -H "Content-Type: application/octet-stream" \
          --data-binary "@$tmp" \
          "$upload_url?name=$filename")
        if [ "$code" = "201" ]; then
          uploaded=$((uploaded + 1))
          echo "✓ $filename"
        else
          echo "✗ $filename: github upload failed (HTTP $code)" >&2
          FAILED=1
        fi
      done
      echo "forgejo-release-shadow: $uploaded/$asset_count assets mirrored for $FORGEJO_TAG"
      exit "$FAILED"
    '';
  };

  branchProtectScript = pkgs.writeShellApplication {
    name = "forgejo-branch-protect";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
    ];
    text = ''
      # Protect the default branch of every CANONICAL (primary) repo
      # (staged-primary plan T22): normal pushes stay open (the owner is
      # the only writer on this instance), force pushes and branch
      # deletions are blocked by the API defaults once a protection rule
      # exists. Sync-unit phase 6, same FORGEJO_CANONICAL_REPOS env as
      # the push-mirror phase; runs AFTER flip (refuses mirrors loudly).
      FORGEJO_URL="''${FORGEJO_URL:-https://forgejo.home.lan}"
      FORGEJO_OWNER="${primaryUser}"
      FORGEJO_TOKEN="''${FORGEJO_TOKEN:-}"
      REPOS="''${FORGEJO_CANONICAL_REPOS:-}"

      if [ -z "$FORGEJO_TOKEN" ]; then
        echo "Error: FORGEJO_TOKEN must be set" >&2
        exit 1
      fi
      if [ -z "$REPOS" ]; then
        echo "forgejo-branch-protect: canonicalRepos empty — nothing to do"
        exit 0
      fi

      read -r -a repos <<< "$REPOS"
      FAILED=0
      for name in "''${repos[@]}"; do
        repo=$(curl -sf --compressed \
          -H "Authorization: token $FORGEJO_TOKEN" \
          "$FORGEJO_URL/api/v1/repos/$FORGEJO_OWNER/$name") || {
          echo "✗ $name: not found on forgejo (canonicalRepos drift?)" >&2
          FAILED=1
          continue
        }
        if [[ "$(echo "$repo" | jq -r '.mirror')" == "true" ]]; then
          echo "✗ $name: still a PULL mirror — branch protection is for primaries (flip first)" >&2
          FAILED=1
          continue
        fi
        branch=$(echo "$repo" | jq -r '.default_branch')
        # Forgejo v15 renamed the route to the plural /branch_protections; the
        # singular path is gone entirely (404 page not found). The list DTO
        # echoes both rule_name and branch_name, so accept either here.
        protected=$(curl -sf --compressed \
          -H "Authorization: token $FORGEJO_TOKEN" \
          "$FORGEJO_URL/api/v1/repos/$FORGEJO_OWNER/$name/branch_protections" \
          | jq --arg branch "$branch" '[.[] | select(((.rule_name // .branch_name) == $branch))] | length') || protected=0
        if [ "''${protected:-0}" != "0" ]; then
          echo "✓ $name: $branch already protected"
          continue
        fi
        code=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
          -H "Authorization: token $FORGEJO_TOKEN" \
          -H "Content-Type: application/json" \
          "$FORGEJO_URL/api/v1/repos/$FORGEJO_OWNER/$name/branch_protections" \
          -d "$(jq -n --arg branch "$branch" \
            '{rule_name: $branch, enable_push: true}')")
        if [[ "$code" == "200" || "$code" == "201" ]]; then
          echo "✓ $name: $branch protected (push open, force-push/delete blocked)"
        else
          echo "✗ $name: branch protection POST failed (HTTP $code)" >&2
          FAILED=1
        fi
      done
      exit "$FAILED"
    '';
  };

  # Post-flip verification (fleet-cutover plan M3): one read-only pass that
  # proves a flip actually landed on a repo — native (mirror=false), Actions
  # armed, .forgejo/workflows present, GitHub push mirror attached, default
  # branch protected. Reuses the exact API shapes of the shipped machinery
  # (flip/branch-protect/attach-org-push-mirrors) so there is one set of
  # verified endpoints, not two. --patch-actions is the only mutation
  # (PATCH has_actions:true), keeping the default run safe to re-run blind.
  postFlipVerifyScript = pkgs.writeShellApplication {
    name = "forgejo-post-flip-verify";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
    ];
    text = ''
      FORGEJO_URL="''${FORGEJO_URL:-https://forgejo.home.lan}"
      FORGEJO_OWNER="${primaryUser}"
      FORGEJO_TOKEN="''${FORGEJO_TOKEN:-}"

      usage() {
        echo "Usage: forgejo-post-flip-verify <repo> [--patch-actions]" >&2
        echo "  --patch-actions: PATCH has_actions=true when Actions is off" >&2
        exit 1
      }
      [[ $# -ge 1 && $# -le 2 ]] || usage
      repo="$1"
      patch_actions=false
      [[ "''${2:-}" == "--patch-actions" ]] && patch_actions=true
      if [ -z "$FORGEJO_TOKEN" ]; then
        echo "Error: FORGEJO_TOKEN not set (root: /var/lib/forgejo/.admin-token.env; agent handoff: privileged batch doc Phase E)" >&2
        exit 1
      fi

      api="$FORGEJO_URL/api/v1/repos/$FORGEJO_OWNER/$repo"
      fails=0
      report() { # report <label> <ok 0|1> <detail>
        if [ "$2" -eq 0 ]; then
          echo "✓ $1''${3:-}"
        else
          echo "✗ $1''${3:-}"
          fails=$((fails + 1))
        fi
      }

      # 1. repo exists and is native (mirror=false), like the flip verifier.
      repo_json=$(curl -s --compressed \
        -H "Authorization: token $FORGEJO_TOKEN" \
        "$api") || { echo "✗ $repo: forgejo unreachable" >&2; exit 1; }
      if ! echo "$repo_json" | jq -e '.mirror != null' >/dev/null; then
        echo "✗ $repo: not found on forgejo ($FORGEJO_OWNER/$repo)" >&2
        exit 1
      fi
      branch=$(echo "$repo_json" | jq -r '.default_branch')
      if [ "$(echo "$repo_json" | jq -r '.mirror')" = "false" ]; then
        report "native repo (mirror=false)" 0 ""
      else
        report "native repo" 1 " (still a PULL mirror — flip first)"
      fi

      # 2. Actions armed (the flip arms it; PATCH back if it drifted).
      if [ "$(echo "$repo_json" | jq -r '.has_actions // false')" = "true" ]; then
        report "Actions armed" 0 ""
      elif [ "$patch_actions" = true ]; then
        code=$(curl -s -o /dev/null -w '%{http_code}' -X PATCH \
          -H "Authorization: token $FORGEJO_TOKEN" \
          -H "Content-Type: application/json" \
          -d '{"has_actions":true}' \
          "$api")
        if [ "$code" = "200" ]; then
          report "Actions armed (PATCHed has_actions=true)" 0 ""
        else
          report "Actions armed" 1 " (PATCH failed HTTP $code)"
        fi
      else
        report "Actions armed" 1 " (off — re-run with --patch-actions)"
      fi

      # 3. .forgejo/workflows carries both generated files (contents API;
      #     non-array response = missing dir — the phantom-green guard).
      wf=$(curl -s --compressed -H "Authorization: token $FORGEJO_TOKEN" \
        "$api/contents/.forgejo/workflows")
      if echo "$wf" | jq -e 'type == "array"' >/dev/null \
        && [ "$(echo "$wf" | jq '[.[] | select(.name == "ci.yml")] | length')" -ge 1 ] \
        && [ "$(echo "$wf" | jq '[.[] | select(.name == "release.yml")] | length')" -ge 1 ]; then
        report "workflows (ci.yml + release.yml)" 0 ""
      else
        report "workflows" 1 " (.forgejo/workflows missing or incomplete — regenerate with the wizard)"
      fi

      # 4. GitHub push mirror attached (same endpoint as phase-5 attach).
      pm=$(curl -s --compressed -H "Authorization: token $FORGEJO_TOKEN" \
        "$api/push_mirrors")
      if echo "$pm" | jq -e 'type == "array"' >/dev/null; then
        pm_n=$(echo "$pm" | jq 'length')
        if [ "$pm_n" -ge 1 ]; then
          report "push mirror attached" 0 " ($pm_n mirror(s))"
        else
          report "push mirror attached" 1 " (sync unit phase 5 / forgejo-attach-org-push-mirrors.sh)"
        fi
      else
        report "push mirror attached" 1 " (listing not an array)"
      fi

      # 5. Default branch protected (same endpoint as forgejo-branch-protect;
      #    plural path — Forgejo v15 renamed /branch_protection away).
      prot=$(curl -s --compressed -H "Authorization: token $FORGEJO_TOKEN" \
        "$api/branch_protections")
      if echo "$prot" | jq -e 'type == "array"' >/dev/null; then
        prot_hit=$(echo "$prot" | jq --arg b "$branch" '[.[] | select(((.rule_name // .branch_name) == $b))] | length')
        if [ "$prot_hit" -ge 1 ]; then
          report "branch protection ($branch)" 0 ""
        else
          report "branch protection ($branch)" 1 " (run forgejo-branch-protect)"
        fi
      else
        report "branch protection" 1 " (listing not an array)"
      fi

      echo "=== post-flip verify $FORGEJO_OWNER/$repo: failures=$fails"
      [ "$fails" -eq 0 ]
    '';
  };

  flipRepoScript = pkgs.writeShellApplication {
    name = "forgejo-flip-repo";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
      pkgs.gh
      pkgs.coreutils
      pkgs.gnugrep
    ];
    text = ''
      usage() {
        echo "Usage: forgejo-flip-repo <name> [--dry-run]" >&2
        exit 1
      }
      die() { echo "ERROR: $*" >&2; exit 1; }

      [[ $# -ge 1 && $# -le 2 ]] || usage
      name="$1"
      dry_run=0
      [[ "''${2:-}" == "--dry-run" ]] && dry_run=1
      [[ $# -eq 2 && "$dry_run" -eq 0 ]] && usage

      FORGEJO_URL="${forgejoUrl}"
      FORGEJO_OWNER="${primaryUser}"
      FORGEJO_TOKEN="''${FORGEJO_TOKEN:-}"
      GITHUB_TOKEN="''${GITHUB_TOKEN:-}"
      GITHUB_USER="''${GITHUB_USER:-}"
      RECONCILE_DIR="''${FORGEJO_RECONCILE_STATE_DIR:-''${XDG_STATE_HOME:-$HOME/.local/state}/forgejo-mirror-reconcile}"

      [[ -n "$FORGEJO_TOKEN" && -n "$GITHUB_TOKEN" && -n "$GITHUB_USER" ]] \
        || die "FORGEJO_TOKEN / GITHUB_TOKEN / GITHUB_USER must all be set"

      echo "=== forgejo-flip-repo: $name ==="

      repo=$(curl -sf --compressed \
        -H "Authorization: token $FORGEJO_TOKEN" \
        "$FORGEJO_URL/api/v1/repos/$FORGEJO_OWNER/$name") \
        || die "$name not found on forgejo"
      [[ "$(echo "$repo" | jq -r '.owner.login')" == "$FORGEJO_OWNER" ]] \
        || die "$name is not owned by $FORGEJO_OWNER (starred org?) — out of scope"
      [[ "$(echo "$repo" | jq -r '.mirror')" == "true" ]] \
        || die "$name is NOT a pull mirror — native repos are primary data, refusing"
      if [[ -f "$RECONCILE_DIR/pending-deletes.txt" ]] \
        && grep -ixqF "$name" "$RECONCILE_DIR/pending-deletes.txt"; then
        die "$name has a pending reconcile verdict (rename in flight) — resolve first"
      fi

      gh_repo=$(gh api "repos/$GITHUB_USER/$name") \
        || die "$name not found on GitHub ($GITHUB_USER) — nothing to import from"
      gh_branch=$(echo "$gh_repo" | jq -r '.default_branch')
      gh_issues=$(echo "$gh_repo" | jq -r '.open_issues_count')
      gh_private=$(echo "$gh_repo" | jq -r '.private')
      gh_desc=$(echo "$gh_repo" | jq -r '.description // ""')

      echo "  source: github.com/$GITHUB_USER/$name (branch=$gh_branch open_issues=$gh_issues private=$gh_private)"
      echo "  plan:   DELETE disposable mirror -> migrate mirror:false (issues+PRs+labels+milestones+releases+wiki+lfs) -> attach push mirror (8h, sync_on_commit)"
      if [[ "$dry_run" -eq 1 ]]; then
        echo "DRY RUN: no changes made"
        exit 0
      fi

      code=$(curl -s -o /dev/null -w "%{http_code}" -X DELETE \
        -H "Authorization: token $FORGEJO_TOKEN" \
        "$FORGEJO_URL/api/v1/repos/$FORGEJO_OWNER/$name")
      [[ "$code" == "204" || "$code" == "200" ]] \
        || die "DELETE of mirror $name failed (HTTP $code) — nothing changed, aborting"

      code=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
        -H "Authorization: token $FORGEJO_TOKEN" \
        -H "Content-Type: application/json" \
        "$FORGEJO_URL/api/v1/repos/migrate" \
        -d "$(jq -n \
          --arg clone "https://github.com/$GITHUB_USER/$name.git" \
          --arg repo_name "$name" \
          --arg description "$gh_desc" \
          --argjson private "$gh_private" \
          --arg auth "$GITHUB_TOKEN" \
          --argjson uid 1 \
          '{
            clone_addr: $clone,
            repo_name: $repo_name,
            uid: $uid,
            auth_token: $auth,
            mirror: false,
            private: $private,
            description: $description,
            wiki: true,
            labels: true,
            issues: true,
            pull_requests: true,
            releases: true,
            milestones: true,
            lfs: true,
            service: "github"
          }')")
      if [[ "$code" != "200" && "$code" != "201" ]]; then
        die "migrate of $name failed (HTTP $code) — mirror already deleted. Recovery: re-run this script, or forgejo-mirror-github recreates the mirror"
      fi

      repo2=$(curl -sf --compressed \
        -H "Authorization: token $FORGEJO_TOKEN" \
        "$FORGEJO_URL/api/v1/repos/$FORGEJO_OWNER/$name") \
        || die "post-flip GET failed — repo not readable after migrate"
      [[ "$(echo "$repo2" | jq -r '.mirror')" == "false" ]] \
        || die "post-flip verify failed: mirror flag still true"
      fj_branch=$(echo "$repo2" | jq -r '.default_branch')
      [[ "$fj_branch" == "$gh_branch" ]] \
        || die "post-flip verify failed: default branch '$fj_branch' != GitHub '$gh_branch'"
      # GitHub's open_issues_count counts issues AND pull requests; Forgejo
      # splits the same population into open_issues_count (issues only) and
      # open_pr_counter. Compare like-for-like — a PR-only repo (0 real
      # issues) must not false-fail the verify AFTER a successful import
      # (gogenfilter flip 2026-10-25: 11 open PRs imported, script died here
      # and skipped the push-mirror attach).
      fj_issues=$(echo "$repo2" | jq -r '.open_issues_count')
      fj_prs=$(echo "$repo2" | jq -r '.open_pr_counter')
      if [[ "$gh_issues" -gt 0 && $((fj_issues + fj_prs)) -eq 0 ]]; then
        die "post-flip verify failed: GitHub had $gh_issues open issues+PRs but forgejo imported 0 (issues=$fj_issues prs=$fj_prs)"
      fi

      attached=$(curl -sf --compressed \
        -H "Authorization: token $FORGEJO_TOKEN" \
        "$FORGEJO_URL/api/v1/repos/$FORGEJO_OWNER/$name/push_mirrors" | jq 'length') || attached=0
      if [[ "$attached" == "0" ]]; then
        code=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
          -H "Authorization: token $FORGEJO_TOKEN" \
          -H "Content-Type: application/json" \
          "$FORGEJO_URL/api/v1/repos/$FORGEJO_OWNER/$name/push_mirrors" \
          -d "$(jq -n \
            --arg remote "https://github.com/$GITHUB_USER/$name.git" \
            --arg username "$GITHUB_USER" \
            --arg password "$GITHUB_TOKEN" \
            '{remote_address: $remote, remote_username: $username, remote_password: $password, interval: "8h", sync_on_commit: true}')")
        [[ "$code" == "200" || "$code" == "201" ]] \
          || die "push mirror attach failed (HTTP $code) — repo is native+imported; attach via forgejo-push-mirror later"
      fi
      listed=$(curl -sf --compressed \
        -H "Authorization: token $FORGEJO_TOKEN" \
        "$FORGEJO_URL/api/v1/repos/$FORGEJO_OWNER/$name/push_mirrors" | jq 'length') || listed=0
      [[ "$listed" != "0" ]] || die "post-flip verify failed: no push mirror listed"

      echo "FLIPPED $name: native + full import (branch=$fj_branch issues=$fj_issues) + push mirror attached"
    '';
  };

  # Dead pull-mirror detection (staged-primary plan M07 — REDESIGNED
  # 2026-09-18 after the plan's mirror_updated-vs-updated_at heuristic was
  # falsified against the live forgejo: every mirror, including the known
  # frozen ones, carries a FRESH mirror_updated because TouchMirror
  # advances the same column on FAILED syncs (services/mirror/mirror_pull.go
  # SyncPullMirror -> models/repo TouchMirror), and idle-but-healthy
  # mirrors carry frozen updated_at — the pair cannot separate dead from
  # idle). Authoritative per-repo signal: the `notice` table — every FAILED
  # pull-mirror sync writes a Type=1 row "Failed to update mirror
  # repository '<path>.git'" (runSync -> CreateRepositoryNotice). Known
  # stale names (renamed / transferred / upstream-deleted — they 404
  # forever by design) are subtracted via the reconcile script's
  # known-stale.txt state file.
  #
  # Fail-closed: unreadable DB, unreadable stale file, or sqlite failure
  # => scrape_errors 1 and the dead_candidates line is ABSENT (the Gatus
  # check goes red; no phantom zeros).
  mirrorHealthScript = pkgs.writeShellApplication {
    name = "forgejo-mirror-health";
    runtimeInputs = [
      pkgs.sqlite
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.gnused
    ];
    text = ''
      DB="''${FORGEJO_DB:-${stateDir}/data/forgejo.db}"
      STALE_FILE="''${FORGEJO_KNOWN_STALE:-/home/${primaryUser}/.local/state/forgejo-mirror-reconcile/known-stale.txt}"
      WINDOW="''${FORGEJO_DEAD_WINDOW:-86400}"
      SYNC_INTERVAL="''${FORGEJO_MIRROR_SYNC_INTERVAL:-7200}"
      TF_DIR="''${FORGEJO_MIRROR_HEALTH_TEXTFILE_DIR:-/var/lib/prometheus-node-exporter/textfile_collectors}"

      publish() {
        if [[ ! -d "$TF_DIR" ]]; then
          echo "(metrics: textfile dir absent — skipping prom publish)"
          return 0
        fi
        local tmp
        tmp=$(mktemp "$TF_DIR/forgejo-mirror-health.XXXXXX") || return 0
        cat > "$tmp"
        chmod 644 "$tmp"
        mv "$tmp" "$TF_DIR/forgejo_mirror_health.prom" 2>/dev/null \
          || { echo "warn: cannot publish forgejo_mirror_health.prom" >&2; rm -f "$tmp"; }
      }

      if [[ ! -r "$DB" ]]; then
        echo "forgejo-mirror-health: DB not readable: $DB" >&2
        printf '# forgejo mirror health metrics\nforgejo_mirror_health_scrape_errors 1\n' | publish
        exit 0
      fi
      if [[ ! -r "$STALE_FILE" ]]; then
        echo "forgejo-mirror-health: known-stale file missing: $STALE_FILE (first reconcile run after deploy publishes it)" >&2
        printf '# forgejo mirror health metrics\nforgejo_mirror_health_scrape_errors 1\n' | publish
        exit 0
      fi

      cutoff=$(( $(date +%s) - WINDOW ))
      rc=0
      rows=$(sqlite3 -readonly "$DB" ".timeout 5000" \
        "SELECT description FROM notice WHERE type = 1 AND created_unix > $cutoff" 2>/dev/null) || rc=$?
      if [[ "$rc" -ne 0 ]]; then
        echo "forgejo-mirror-health: sqlite query failed (rc=$rc)" >&2
        printf '# forgejo mirror health metrics\nforgejo_mirror_health_scrape_errors 1\n' | publish
        exit 0
      fi

      persistence_bar=$(( WINDOW / SYNC_INTERVAL - 1 ))
      if (( persistence_bar < 2 )); then
        persistence_bar=2
      fi
      dead=0
      flaky=0
      while read -r failures name; do
        [[ -n "$name" ]] || continue
        grep -ixqF "$name" "$STALE_FILE" && continue
        if (( failures >= persistence_bar )); then
          dead=$((dead + 1))
          echo "  dead candidate: $name ($failures failed syncs in 24h, not known-stale)"
        else
          flaky=$((flaky + 1))
          echo "  flaky candidate: $name ($failures failed sync(s) in 24h, below the persistence bar of $persistence_bar, not known-stale)"
        fi
      done < <(printf '%s\n' "$rows" \
        | grep "Failed to update mirror repository '" \
        | grep -v " repository wiki '" \
        | cut -d"'" -f2 \
        | while IFS= read -r p; do basename "$p" .git; done \
        | sort | uniq -c)

      # Prune-notice class (2026-10-16 full notices review): `remote prune`
      # failures write Type=1 rows "Failed to prune mirror repository
      # (<owner>/<name>) references: ..." — the update-notice grep above is
      # blind to them (the FETCH itself succeeds and stays fresh; only stale
      # remote-tracking refs accumulate). Same fail-closed subtraction of
      # known-stale flat names.
      prune=0
      while IFS= read -r n; do
        [[ -n "$n" ]] || continue
        grep -ixqF "$n" "$STALE_FILE" && continue
        prune=$((prune + 1))
        echo "  prune candidate: $n (remote prune failing, not known-stale)"
      done < <(printf '%s\n' "$rows" \
        | sed -n 's/^Failed to prune mirror repository (\([^)]*\)) references:.*/\1/p' \
        | cut -d/ -f2 \
        | sort -u)

      {
        echo "# forgejo mirror health metrics"
        echo "forgejo_mirror_health_scrape_errors 0"
        echo "forgejo_mirror_dead_candidates $dead"
        echo "forgejo_mirror_health_flaky_candidates $flaky"
        echo "forgejo_mirror_health_prune_candidates $prune"
      } | publish
    '';
  };

  # Live-forge census (staged-primary plan M08): native-vs-mirror split
  # per owner/org — the flip-rollout tracking numbers. Operator-run at
  # gates (sudo systemctl start forgejo-census; journalctl -u forgejo-census).
  censusScript = pkgs.writeShellApplication {
    name = "forgejo-census";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
      pkgs.coreutils
    ];
    text = ''
      FORGEJO_URL="${forgejoUrl}"
      FORGEJO_TOKEN="''${FORGEJO_TOKEN:-}"

      if [[ -z "$FORGEJO_TOKEN" ]]; then
        echo "Error: FORGEJO_TOKEN not set" >&2
        exit 1
      fi

      ALL=$(mktemp)
      trap 'rm -f "$ALL"' EXIT

      page=1
      while true; do
        response=$(curl -s --compressed -H "Authorization: token $FORGEJO_TOKEN" \
          "$FORGEJO_URL/api/v1/user/repos?limit=50&page=$page")
        n=$(echo "$response" | jq -r 'if type == "array" then length else -1 end') || n="-1"
        [[ "$n" == "-1" ]] && { echo "Error: forgejo listing failed: $(echo "$response" | jq -r '.message // "unknown"')" >&2; exit 1; }
        echo "$response" >> "$ALL"
        [[ "$n" -lt 50 ]] && break
        page=$((page + 1))
      done

      echo "=== forgejo census ($(date -u +%FT%TZ)) ==="
      jq -s '
        add
        | {
            total: length,
            native: ([.[] | select(.mirror != true)] | length),
            mirror: ([.[] | select(.mirror == true)] | length),
            per_owner: (
              [group_by(.owner.login)[] | {
                owner: .[0].owner.login,
                native: ([.[] | select(.mirror != true)] | length),
                mirror: ([.[] | select(.mirror == true)] | length)
              }]
            )
          }
      ' "$ALL"
    '';
  };

  setupScript = pkgs.writeShellApplication {
    name = "forgejo-setup";
    runtimeInputs = [ pkgs.systemd ];
    text = ''
      echo "=== Forgejo Setup Helper ==="
      echo ""
      echo "1. Forgejo is running at: ${forgejoUrl}"
      echo "2. Create your admin account in the web UI"
      echo ""
      echo "3. Create tokens:"
      echo "   - Forgejo: ${forgejoUrl}/user/settings/applications"
      echo "   - GitHub: https://github.com/settings/tokens/new (select 'repo' scope)"
      echo ""
      echo "4. Run initial sync:"
      echo "   forgejo-mirror-github      # Mirror your repos"
      echo "   forgejo-mirror-starred     # Mirror starred repos"
      echo ""
      echo "After setup, mirrors sync automatically every 30 minutes."
      echo ""
      echo "Status:"
      systemctl is-active forgejo && echo "✓ Forgejo service: running" || echo "✗ Forgejo service: stopped"
      systemctl is-active forgejo-github-sync.timer && echo "✓ Sync timer: active" || echo "✗ Sync timer: inactive"
    '';
  };

  ensurePasswordFile = pkgs.writeShellApplication {
    name = "forgejo-ensure-password-file";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      PASS_FILE="${stateDir}/.admin-password"
      if [ ! -f "$PASS_FILE" ]; then
        head -c 32 /dev/urandom | base64 > "$PASS_FILE"
      fi
      chown forgejo:forgejo "$PASS_FILE"
      chmod 600 "$PASS_FILE"
    '';
  };

  adminSetup = pkgs.writeShellApplication {
    name = "forgejo-admin-setup";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
    ];
    text = ''
      ADMIN_USER="${primaryUser}"
      ADMIN_EMAIL="${primaryUser}@local"
      PASS_FILE="${stateDir}/.admin-password"
      FORGEJO=${lib.getExe forgejoPkg}

      ADMIN_PASS="$(head -n1 "$PASS_FILE" | tr -d '\n')"

      if ! $FORGEJO admin user list | grep -q "$ADMIN_USER"; then
        echo "Creating Forgejo admin user: $ADMIN_USER"
        $FORGEJO admin user create \
          --username "$ADMIN_USER" \
          --password "$ADMIN_PASS" \
          --email "$ADMIN_EMAIL" \
          --admin \
          --must-change-password=false
      else
        echo "Ensuring password matches for $ADMIN_USER"
        $FORGEJO admin user change-password \
          --username "$ADMIN_USER" \
          --password "$ADMIN_PASS" \
          --must-change-password=false 2>/dev/null || true
      fi
    '';
  };

  # Runs AS the forgejo user (tokenGen idiom): the CLI talks to the DB
  # directly, no runuser/PAM needed (runuser cannot init a PAM session inside
  # harden {}, documented gotcha). The staged token is delivered to /run by
  # hermesForgejoTokenDeliver via the unit's "+"-prefixed ExecStartPost.
  hermesForgejoToken = pkgs.writeShellApplication {
    name = "forgejo-hermes-token";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.gawk
      pkgs.curl
      pkgs.jq
    ];
    text = ''
      # Idempotent: create hermes-agent user (unprivileged, no UI login needed),
      # mint a write:repository-scoped token, grant write on every repo owned
      # by the primary user, stage the token for hermes delivery.
      #
      # Owner decision 2026-09-23: hermes-agent gets READ+WRITE on all
      # lars-owned forgejo repos (supersedes the 2026-08-19 read-only
      # bring-up). Repo-level deletion stays structurally impossible:
      # DELETE /repos/{owner}/{repo} requires OWNER/ADMIN on the repo, and a
      # write-role collaborator never has it. Within a repo, write DOES allow
      # branch/tag/file deletion and force-push — if that ever needs limiting,
      # per-repo branch protection rules are the lever.
      # NOT --restricted: restricted users cannot see other users' PUBLIC repos,
      # which would defeat the purpose. Least privilege here = normal user that
      # owns nothing + write:repository token + per-repo collaborator grants.
      set -euo pipefail

      FORGEJO=${lib.getExe forgejoPkg}
      export FORGEJO_WORK_DIR=${stateDir}
      # Persisted forgejo-only staging file: survives reboots so the reuse path
      # works and tokens do not accumulate. The /run copy is (re)installed by
      # ExecStartPost on every run.
      STAGED_TOKEN_FILE=${stateDir}/hermes-agent.token
      FORGEJO_USER_NAME=hermes-agent
      FORGEJO_USER_EMAIL=hermes-agent@noreply.forgejo.home.lan

      # Fail fast if Forgejo never comes up: --fail treats HTTP errors as errors,
      # bounded connect/total timeouts prevent a hung curl per iteration.
      for _ in $(seq 1 30); do
        curl -sf --connect-timeout 3 --max-time 5 -o /dev/null "${forgejoUrl}/" && break
        sleep 1
      done
      curl -sf --connect-timeout 3 --max-time 5 -o /dev/null "${forgejoUrl}/" || {
        echo "ERROR: Forgejo not reachable at ${forgejoUrl} after 30 attempts" >&2
        exit 1
      }

      # 1. user (create-or-verify; password is random and never delivered —
      #    the token is the only credential that leaves this box).
      #    Parse the pinned forgejo CLI table (verified against the 15.0.7
      #    binary + source: header format "ID\tUsername\tEmail\tIsActive\t
      #    IsAdmin\t2FA" rendered by tabwriter.NewWriter(5, 0, 1, ' ', 0),
      #    i.e. SPACE-padded columns — no literal tabs in the output).
      #    Usernames and emails cannot contain whitespace, so whitespace
      #    field-splitting is exact; mapping columns by the header row keeps
      #    the parser order-independent. Match the EXACT username first, then
      #    verify that row's email: a plain email grep false-positives on any
      #    other user whose address merely contains "hermes-agent", skipping
      #    creation and failing much later at token generation with a
      #    confusing user-not-found error.
      USER_LIST=$("$FORGEJO" admin user list) || {
        echo "ERROR: forgejo admin user list failed" >&2
        exit 1
      }
      FOUND_EMAIL=$(printf '%s\n' "$USER_LIST" | awk -v want="$FORGEJO_USER_NAME" '
        NR == 1 {
          for (i = 1; i <= NF; i++) {
            if ($i == "Username") user_col = i
            if ($i == "Email") email_col = i
          }
          if (!user_col || !email_col) {
            print "ERROR: forgejo admin user list output has no Username/Email columns" > "/dev/stderr"
            exit 2
          }
          next
        }
        $user_col == want { print $email_col }
      ') || {
        echo "ERROR: could not parse forgejo admin user list output" >&2
        exit 1
      }
      if [ -z "$FOUND_EMAIL" ]; then
        echo "Creating Forgejo user: $FORGEJO_USER_NAME"
        "$FORGEJO" admin user create \
          --username "$FORGEJO_USER_NAME" \
          --email "$FORGEJO_USER_EMAIL" \
          --random-password \
          --must-change-password=false
      elif [ "$FOUND_EMAIL" != "$FORGEJO_USER_EMAIL" ]; then
        echo "ERROR: Forgejo user $FORGEJO_USER_NAME exists with email '$FOUND_EMAIL' (expected '$FORGEJO_USER_EMAIL') — fix the account or the configured email" >&2
        exit 1
      else
        echo "User $FORGEJO_USER_NAME already exists"
      fi

      # 2. token — reuse only when BOTH valid AND write-scoped; else mint.
      #    Scope is fixed at forgejo-token creation, so the 2026-09-23
      #    read->write upgrade is detected via a marker file next to the
      #    staged token: a missing/mismatched marker forces regeneration even
      #    though the old read-only token is still cryptographically valid.
      #    The validity probe MUST stay in the repository scope category:
      #    GET /api/v1/user requires the "user" scope (403 for a
      #    repository-only token), and GET /api/v1/user/repos requires
      #    BOTH user and repository categories (group middleware composes
      #    AND-style; verified against forgejo 15.0.6 routers/api/v1/api.go +
      #    modules/web/route.go). GET /api/v1/repos/search sits in the
      #    repository-scoped group only: 200 for this token, 401 once revoked
      #    (invalid tokens are rejected by the auth middleware before routing).
      #    NO early exit on the valid path: the collaborator sweep below must
      #    run on EVERY run so newly created repos converge.
      WANT_SCOPE=write:repository,write:user  # 2026-10-16 owner decision: +write:user so hermes-agent can sync its own avatar
      SCOPE_MARKER=${stateDir}/hermes-agent.token.scope
      MARKER_SCOPE=""
      if [ -f "$SCOPE_MARKER" ]; then
        MARKER_SCOPE=$(cat "$SCOPE_MARKER")
      fi

      NEED_MINT=1
      if [ -s "$STAGED_TOKEN_FILE" ]; then
        CANDIDATE=$(cat "$STAGED_TOKEN_FILE")
        if [ "$MARKER_SCOPE" != "$WANT_SCOPE" ]; then
          echo "Existing token scope is ''${MARKER_SCOPE:-UNSET}, want '$WANT_SCOPE'; regenerating (owner decision 2026-09-23)"
        elif curl -sf --connect-timeout 3 --max-time 10 \
          -H "Authorization: token $CANDIDATE" \
          "${forgejoUrl}/api/v1/repos/search?limit=1" >/dev/null 2>&1; then
          echo "Existing hermes-agent token still valid ($WANT_SCOPE)"
          NEED_MINT=0
        else
          echo "Existing token invalid; regenerating"
        fi
      fi

      if [ "$NEED_MINT" -eq 1 ]; then
        TOKEN=$("$FORGEJO" admin user generate-access-token \
          --username "$FORGEJO_USER_NAME" \
          --token-name "hermes-agent-$(date +%s)" \
          --scopes "$WANT_SCOPE" \
          --raw) || TOKEN=""

        if ! echo "$TOKEN" | grep -qE '^[0-9a-f]{40}$'; then
          echo "ERROR: token generation failed for hermes-agent" >&2
          exit 1
        fi

        # 3. stage forgejo-only; ExecStartPost installs the hermes copy at
        #    /run/hermes-forgejo-token (0400 hermes:hermes, tmpfs)
        #    Atomic install: the existing 0400 file is read-only even for the
        #    forgejo owner, so a bare redirect would EACCES on regeneration.
        #    The scope marker rides the same mktemp (NOT a secret — readable).
        TMP_TOKEN_FILE=$(mktemp "$STAGED_TOKEN_FILE.XXXXXX")
        trap 'rm -f "$TMP_TOKEN_FILE"' EXIT
        printf '%s' "$TOKEN" > "$TMP_TOKEN_FILE"
        install -m 0400 "$TMP_TOKEN_FILE" "$STAGED_TOKEN_FILE"
        printf '%s' "$WANT_SCOPE" > "$TMP_TOKEN_FILE"
        install -m 0444 "$TMP_TOKEN_FILE" "$SCOPE_MARKER"
        rm -f "$TMP_TOKEN_FILE"
        trap - EXIT
        echo "hermes-agent token staged at $STAGED_TOKEN_FILE (scope: $WANT_SCOPE)"
      fi

      # 4. grant write on every repo owned by the primary user (converger:
      #    this unit re-runs on boot + every deploy, so NEW repos pick up
      #    the grant automatically). Personal repos cannot be bulk-shared
      #    in forgejo — the per-repo collaborator PUT is the only mechanism
      #    (org teams would need a repo migration; org-owned repos are
      #    deliberately out of scope). Uses the primary user's provisioning
      #    token (forgejo-generate-token, --scopes all); the unit already
      #    orders after that service. PUT /repos/{owner}/{repo}/collaborators/
      #    hermes-agent is idempotent (200/204). Mirror repos reject pushes
      #    at the forgejo level, so the grant is inert there. Listing
      #    failure is SYSTEMIC -> exit 1 (OnFailure pages). Per-repo failures
      #    WARN (github-auto-assign threshold doctrine): only a 100%-failure
      #    sweep counts as systemic.
      ADMIN_TOKEN_FILE=${stateDir}/.admin-token.env
      LARS_TOKEN=""
      if [ -f "$ADMIN_TOKEN_FILE" ]; then
        LARS_TOKEN=$(grep -E '^FORGEJO_TOKEN=[0-9a-f]{40}$' "$ADMIN_TOKEN_FILE" | cut -d= -f2) || LARS_TOKEN=""
      fi
      if [ -z "$LARS_TOKEN" ]; then
        echo "ERROR: primary-user API token missing/invalid at $ADMIN_TOKEN_FILE — forgejo-generate-token must have run first" >&2
        exit 1
      fi

      GRANTED=0
      FAILED=0
      page=1
      while :; do
        REPOS_JSON=$(curl -sf --connect-timeout 3 --max-time 20 \
          -H "Authorization: token $LARS_TOKEN" \
          "${forgejoUrl}/api/v1/user/repos?type=owner&limit=50&page=$page") || {
          echo "ERROR: repo listing failed (page $page) — API token lacks scope or forgejo is degraded" >&2
          exit 1
        }
        COUNT=$(printf '%s' "$REPOS_JSON" | jq 'length')
        if [ "$COUNT" -eq 0 ]; then break; fi
        mapfile -t REPO_NAMES < <(printf '%s' "$REPOS_JSON" | jq -r '.[].full_name')
        for fn in "''${REPO_NAMES[@]}"; do
          code=$(curl -s -o /dev/null -w '%{http_code}' --connect-timeout 3 --max-time 20 \
            -X PUT \
            -H "Authorization: token $LARS_TOKEN" \
            -H 'Content-Type: application/json' \
            -d '{"permission":"write"}' \
            "${forgejoUrl}/api/v1/repos/$fn/collaborators/hermes-agent") || code="000"
          case "$code" in
            200|204) GRANTED=$((GRANTED + 1)) ;;
            *)
              FAILED=$((FAILED + 1))
              echo "WARN: collaborator grant failed for $fn (HTTP $code)" >&2
              ;;
          esac
        done
        page=$((page + 1))
      done
      echo "Collaborator sweep: $GRANTED repo(s) granted/confirmed, $FAILED failure(s)"
      if [ "$GRANTED" -eq 0 ] && [ "$FAILED" -gt 0 ]; then
        echo "ERROR: every collaborator grant failed — systemic misconfiguration (token scope? API downgrade?)" >&2
        exit 1
      fi
    '';
  };

  # Installed by forgejo-hermes-token's "+"-prefixed ExecStartPost: runs with
  # FULL privileges (outside harden {}), where chown to the hermes user works
  # without capabilities on the sandboxed main process (gitea-runner's
  # +forgejo-gen-runner-token idiom).
  # hermesCfg (defined in the let binding above) falls back to {} when the
  # hermes module is absent, so this script still builds for standalone forgejo.
  inherit hermesCfg;
  inherit civiewCfg;
  hermesForgejoTokenDeliver = pkgs.writeShellApplication {
    name = "forgejo-hermes-token-deliver";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      set -euo pipefail
      install \
        -o ${hermesCfg.user or "hermes"} \
        -g ${hermesCfg.group or "hermes"} \
        -m 0400 \
        ${stateDir}/hermes-agent.token \
        /run/hermes-forgejo-token
    '';
  };

  # Runs AS the forgejo user (tokenGen idiom) for CI View
  # (modules/nixos/services/ciview.nix): mints, or reuses, a READ-ONLY token
  # of the primary user and stages it for civiewForgejoTokenDeliver. The
  # viewer reads what its owner reads: every repository the owner owns or
  # belongs to, private ones included, and nothing can be written with it.
  # Forgejo v15 revokes no token through its API (docs/services/forgejo.md
  # "Token-API & Actions semantics"), so a valid staged token is reused and
  # none is ever minted for a trial: each would stay in the table until a
  # sqlite delete.
  civiewForgejoToken = pkgs.writeShellApplication {
    name = "forgejo-ciview-token";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
      pkgs.gnugrep
    ];
    text = ''
      set -euo pipefail

      FORGEJO=${lib.getExe forgejoPkg}
      export FORGEJO_WORK_DIR=${stateDir}
      # Persisted forgejo-only staging file: it survives reboots, so the reuse
      # path works at every start. The /run copy is installed by the unit's
      # ExecStartPost on each run.
      STAGED_TOKEN_FILE=${stateDir}/ciview.token
      TOKEN_OWNER=${primaryUser}

      for _ in $(seq 1 30); do
        curl -sf --connect-timeout 3 --max-time 5 -o /dev/null "${forgejoUrl}/" && break
        sleep 1
      done
      curl -sf --connect-timeout 3 --max-time 5 -o /dev/null "${forgejoUrl}/" || {
        echo "ERROR: Forgejo not reachable at ${forgejoUrl} after 30 attempts" >&2
        exit 1
      }

      # The validity probe MUST need every scope category the viewer uses:
      # GET /api/v1/user/repos requires the user AND the repository category
      # (the group middleware composes AND-style; the hermesForgejoToken
      # note above reads the same), so a token that lost one of them re-mints,
      # and GET /api/v1/admin/actions/runners requires the admin category
      # (the /runners page of the viewer reads the instance's own runners
      # there). The scope marker beside the staged token makes a changed
      # WANT_SCOPE regenerate a token that is still cryptographically valid.
      WANT_SCOPE=read:repository,read:user,read:organization,read:admin
      SCOPE_MARKER=${stateDir}/ciview.token.scope
      MARKER_SCOPE=""
      if [ -f "$SCOPE_MARKER" ]; then
        MARKER_SCOPE=$(cat "$SCOPE_MARKER")
      fi

      NEED_MINT=1
      if [ -s "$STAGED_TOKEN_FILE" ]; then
        # The token goes into a header file, never onto a command line: a
        # header word would be the argv of the curl process, readable by
        # every local user for the life of the probe.
        CANDIDATE=$(cat "$STAGED_TOKEN_FILE")
        PROBE_HEADER=$(mktemp)
        trap 'rm -f "$PROBE_HEADER"' EXIT
        printf 'Authorization: token %s\n' "$CANDIDATE" > "$PROBE_HEADER"
        if [ "$MARKER_SCOPE" != "$WANT_SCOPE" ]; then
          echo "Existing token scope is ''${MARKER_SCOPE:-UNSET}, want '$WANT_SCOPE'; regenerating"
        elif curl -fs --connect-timeout 3 --max-time 10 \
          -H @"$PROBE_HEADER" \
          "${forgejoUrl}/api/v1/user/repos?limit=1" >/dev/null 2>&1 \
          && curl -fs --connect-timeout 3 --max-time 10 \
          -H @"$PROBE_HEADER" \
          "${forgejoUrl}/api/v1/admin/actions/runners?limit=1&page=1" >/dev/null 2>&1; then
          echo "Existing ciview token still valid ($WANT_SCOPE)"
          NEED_MINT=0
        else
          echo "Existing token invalid; regenerating"
        fi
        rm -f "$PROBE_HEADER"
        trap - EXIT
      fi

      if [ "$NEED_MINT" -eq 1 ]; then
        TOKEN=$("$FORGEJO" admin user generate-access-token \
          --username "$TOKEN_OWNER" \
          --token-name "ciview-$(date +%s)" \
          --scopes "$WANT_SCOPE" \
          --raw) || TOKEN=""

        if ! echo "$TOKEN" | grep -qE '^[0-9a-f]{40}$'; then
          echo "ERROR: token generation failed for $TOKEN_OWNER" >&2
          exit 1
        fi

        # Atomic install: the existing 0400 file is read-only even for the
        # forgejo owner, so a bare redirect would EACCES on regeneration. The
        # scope marker rides the same mktemp (NOT a secret, readable).
        TMP_TOKEN_FILE=$(mktemp "$STAGED_TOKEN_FILE.XXXXXX")
        trap 'rm -f "$TMP_TOKEN_FILE"' EXIT
        printf '%s' "$TOKEN" > "$TMP_TOKEN_FILE"
        install -m 0400 "$TMP_TOKEN_FILE" "$STAGED_TOKEN_FILE"
        printf '%s' "$WANT_SCOPE" > "$TMP_TOKEN_FILE"
        install -m 0444 "$TMP_TOKEN_FILE" "$SCOPE_MARKER"
        rm -f "$TMP_TOKEN_FILE"
        trap - EXIT
        echo "ciview token staged at $STAGED_TOKEN_FILE (scope: $WANT_SCOPE)"
      fi
    '';
  };

  # Installed by forgejo-ciview-token's "+"-prefixed ExecStartPost (the
  # hermes idiom above): the staged token as the ciview service user, 0400,
  # at the path services.ciview.tokenFile names (ciview.nix owns it).
  civiewForgejoTokenDeliver = pkgs.writeShellApplication {
    name = "forgejo-ciview-token-deliver";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      set -euo pipefail
      install \
        -o ${civiewCfg.user or "ciview"} \
        -g ${civiewCfg.group or "ciview"} \
        -m 0400 \
        ${stateDir}/ciview.token \
        ${civiewCfg.tokenFile or "/run/ciview-forgejo-token"}
    '';
  };

  # Runs AS the forgejo user (tokenGen idiom) for the CI runner's checkout:
  # host-mode jobs have no credential plumbing of their own, and
  # actions/checkout's fetch of the internal server URL dies with
  # "could not read Username" (the 2026-12-29 queued-jobs diagnosis — every
  # job of every repository failed at its first step). The runner unit hands
  # this token to git through a credential helper, so the checkout action's
  # fetch authenticates. Scope is deliberately narrow: read:repository
  # clones, nothing writes. read:user rides ONLY because the validity probe
  # (GET /api/v1/user/repos) composes user AND repository categories
  # AND-style (the ciview note above reads the same); without it the probe
  # would 403 and re-mint at every start, growing the token table (forgejo
  # revokes no token through its API). No admin category, ever.
  ciCheckoutForgejoToken = pkgs.writeShellApplication {
    name = "forgejo-ci-checkout-token";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
      pkgs.gnugrep
    ];
    text = ''
      set -euo pipefail

      FORGEJO=${lib.getExe forgejoPkg}
      export FORGEJO_WORK_DIR=${stateDir}
      STAGED_TOKEN_FILE=${stateDir}/ci-checkout.token
      TOKEN_OWNER=${primaryUser}

      for _ in $(seq 1 30); do
        curl -sf --connect-timeout 3 --max-time 5 -o /dev/null "${forgejoUrl}/" && break
        sleep 1
      done
      curl -sf --connect-timeout 3 --max-time 5 -o /dev/null "${forgejoUrl}/" || {
        echo "ERROR: Forgejo not reachable at ${forgejoUrl} after 30 attempts" >&2
        exit 1
      }

      WANT_SCOPE=read:repository,read:user
      SCOPE_MARKER=${stateDir}/ci-checkout.token.scope
      MARKER_SCOPE=""
      if [ -f "$SCOPE_MARKER" ]; then
        MARKER_SCOPE=$(cat "$SCOPE_MARKER")
      fi

      NEED_MINT=1
      if [ -s "$STAGED_TOKEN_FILE" ]; then
        CANDIDATE=$(cat "$STAGED_TOKEN_FILE")
        PROBE_HEADER=$(mktemp)
        trap 'rm -f "$PROBE_HEADER"' EXIT
        printf 'Authorization: token %s\n' "$CANDIDATE" > "$PROBE_HEADER"
        if [ "$MARKER_SCOPE" != "$WANT_SCOPE" ]; then
          echo "Existing token scope is ''${MARKER_SCOPE:-UNSET}, want '$WANT_SCOPE'; regenerating"
        elif curl -fs --connect-timeout 3 --max-time 10 \
          -H @"$PROBE_HEADER" \
          "${forgejoUrl}/api/v1/user/repos?limit=1" >/dev/null 2>&1; then
          echo "Existing ci-checkout token still valid ($WANT_SCOPE)"
          NEED_MINT=0
        else
          echo "Existing ci-checkout token invalid; regenerating"
        fi
        rm -f "$PROBE_HEADER"
        trap - EXIT
      fi

      if [ "$NEED_MINT" -eq 1 ]; then
        TOKEN=$("$FORGEJO" admin user generate-access-token \
          --username "$TOKEN_OWNER" \
          --token-name "ci-checkout-$(date +%s)" \
          --scopes "$WANT_SCOPE" \
          --raw) || TOKEN=""

        if ! echo "$TOKEN" | grep -qE '^[0-9a-f]{40}$'; then
          echo "ERROR: token generation failed for $TOKEN_OWNER" >&2
          exit 1
        fi

        TMP_TOKEN_FILE=$(mktemp "$STAGED_TOKEN_FILE.XXXXXX")
        trap 'rm -f "$TMP_TOKEN_FILE"' EXIT
        printf '%s' "$TOKEN" > "$TMP_TOKEN_FILE"
        install -m 0400 "$TMP_TOKEN_FILE" "$STAGED_TOKEN_FILE"
        printf '%s' "$WANT_SCOPE" > "$TMP_TOKEN_FILE"
        install -m 0444 "$TMP_TOKEN_FILE" "$SCOPE_MARKER"
        rm -f "$TMP_TOKEN_FILE"
        trap - EXIT
        echo "ci-checkout token staged at $STAGED_TOKEN_FILE (scope: $WANT_SCOPE)"
      fi
    '';
  };

  # The git credential helper the runner unit registers through GIT_CONFIG_*
  # env (the runner's own unit env reaches every host-mode job, and git
  # inside the checkout action consults it for the internal server URL).
  # The token rides in as a root-delivered 0440 file in /run (gitea-runner
  # cache group), so it is never on an argv and never in a unit file.
  ciCheckoutCredHelper = pkgs.writeShellApplication {
    name = "forge-checkout-cred-helper";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      set -euo pipefail
      if [ "''${1:-}" = get ]; then
        printf 'username=%s\n' "${primaryUser}"
        printf 'password=%s\n' "$(cat /run/forge-ci-checkout-token)"
      fi
    '';
  };

  # Installed by forgejo-ci-checkout-token's "+"-prefixed ExecStartPost (the
  # ciview deliver idiom): the staged token as 0440 root:gitea-runner-cache
  # in /run. The runner unit joins that group (SupplementaryGroups), so the
  # DynamicUser reads it across switch-renumbered uids.
  ciCheckoutForgejoTokenDeliver = pkgs.writeShellApplication {
    name = "forgejo-ci-checkout-token-deliver";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      set -euo pipefail
      install \
        -o root \
        -g gitea-runner-cache \
        -m 0440 \
        ${stateDir}/ci-checkout.token \
        /run/forge-ci-checkout-token
    '';
  };

  tokenGen = pkgs.writeShellApplication {
    name = "forgejo-token-gen";
    runtimeInputs = [
      pkgs.curl
      pkgs.gnugrep
      pkgs.coreutils
    ];
    text = ''
      ADMIN_USER="${primaryUser}"
      TOKEN_FILE="${stateDir}/.admin-token.env"
      FORGEJO=${lib.getExe forgejoPkg}
      export FORGEJO_WORK_DIR=${stateDir}

      for _ in $(seq 1 30); do
        if curl -s -o /dev/null -w "" "${forgejoUrl}/"; then
          break
        fi
        sleep 1
      done

      FORGEJO_TOKEN=""
      if [ -f "$TOKEN_FILE" ]; then
        if grep -qE '^FORGEJO_TOKEN=[0-9a-f]{40}$' "$TOKEN_FILE" 2>/dev/null; then
          FORGEJO_TOKEN=$(grep -E '^FORGEJO_TOKEN=[0-9a-f]{40}$' "$TOKEN_FILE" | cut -d= -f2)  # dead-guard-ok: exempt: guarded by the preceding grep -q pre-check
        fi
        if [ -n "$FORGEJO_TOKEN" ] && curl -sf -H "Authorization: token $FORGEJO_TOKEN" "${forgejoUrl}/api/v1/user" >/dev/null 2>&1; then
          echo "Forgejo API token still valid, skipping regeneration"
          exit 0
        fi
        echo "Existing token missing or invalid; regenerating"
        FORGEJO_TOKEN=""
      fi

      TOKEN=""
      TOKEN_NAME="sync-$(date +%s)"

      TOKEN=$($FORGEJO admin user generate-access-token \
        --username "$ADMIN_USER" \
        --token-name "$TOKEN_NAME" \
        --scopes all \
        --raw 2>/dev/null) || TOKEN=""

      if ! echo "$TOKEN" | grep -qE '^[0-9a-f]{40}$'; then
        echo "CLI token generation failed or returned invalid token, clearing"
        TOKEN=""
      fi

      if [ -n "$TOKEN" ]; then
        printf 'FORGEJO_TOKEN=%s\n' "$TOKEN" > "$TOKEN_FILE"
        chmod 600 "$TOKEN_FILE"
        echo "API token written to $TOKEN_FILE"
      else
        echo "WARNING: Failed to generate API token"
      fi
    '';
  };

  genRunnerToken = pkgs.writeShellApplication {
    name = "forgejo-gen-runner-token";
    runtimeInputs = [
      pkgs.curl
      pkgs.util-linux
    ];
    text = ''
      TOKEN_FILE="/run/forgejo-runner/token"
      mkdir -p "$(dirname "$TOKEN_FILE")"

      for _ in $(seq 1 60); do
        curl -sf -o /dev/null "${forgejoUrl}/" && break
        sleep 1
      done

      TOKEN=$(runuser -u forgejo -- \
        env FORGEJO_WORK_DIR=${stateDir} \
        ${lib.getExe forgejoPkg} actions generate-runner-token) || {
          echo "ERROR: Failed to generate runner registration token"
          exit 1
        }

      printf 'TOKEN=%s\n' "$TOKEN" > "$TOKEN_FILE"
      chmod 644 "$TOKEN_FILE"
    '';
  };

  # v13 forgejo-runner migration (2026-11-06): the daemon takes its identity
  # from settings.server.connections (uuid+token pair), not the legacy
  # .runner file. Identity provisioning stays boot-time — this ROOT leg
  # (+-prefixed ExecStartPre) carries the live pair out of the legacy
  # /var/lib/gitea-runner/<name>/.runner (the identity the Forgejo server
  # already knows — no re-registration, no duplicate entity) or, on a fresh
  # host, registers via the proven generate-runner-token + act_runner
  # register flow (registration deprecated but functional in v13.2,
  # source-verified), then writes the pair as raw-value files for the
  # unit's preStart replace-secret render. Idempotent: exits clean when
  # both files exist.
  provisionRunner = pkgs.writeShellApplication {
    name = "forgejo-provision-runner";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
      pkgs.forgejo-runner
    ];
    text = ''
      STATE_DIR="/var/lib/forgejo-runner/${hostName}"
      OLD_STATE_DIR="/var/lib/gitea-runner/${hostName}"
      UUID_FILE="$STATE_DIR/.uuid"
      TOKEN_FILE="$STATE_DIR/.token"
      mkdir -vp "$STATE_DIR"

      if [ -s "$UUID_FILE" ] && [ -s "$TOKEN_FILE" ]; then
        echo "provision: connection identity present — nothing to do"
        exit 0
      fi

      runner_file=""
      if [ -s "$OLD_STATE_DIR/.runner" ]; then
        echo "provision: carrying identity from legacy $OLD_STATE_DIR/.runner"
        runner_file="$OLD_STATE_DIR/.runner"
      else
        echo "provision: no legacy identity — registering fresh"
        # TOKEN is defined BY the sourced file; the explicit empty assignment
        # keeps shellcheck honest (SC2153 fired once writeShellApplication
        # started linting at info severity under the 2026-11-06 nixpkgs
        # float, breaking the build) and lets the guard below name the real
        # failure instead of dying on `set -u`.
        TOKEN=""
        # shellcheck source=/dev/null
        source /run/forgejo-runner/token
        if [ -z "$TOKEN" ]; then
          echo "provision: /run/forgejo-runner/token did not define TOKEN" >&2
          exit 1
        fi
        cd "$STATE_DIR"
        act_runner register --no-interactive \
          --instance ${lib.escapeShellArg forgejoUrl} \
          --token "$TOKEN" \
          --name ${lib.escapeShellArg hostName} \
          --labels ${lib.escapeShellArg (lib.concatStringsSep "," runnerLabels)} \
          --config ${runnerConfigFile}
        runner_file="$STATE_DIR/.runner"
      fi

      uuid="$(jq -r '.uuid // empty' "$runner_file")"
      token="$(jq -r '.token // empty' "$runner_file")"
      if [ -z "$uuid" ] || [ -z "$token" ]; then
        echo "provision: no uuid/token pair in $runner_file — cannot render connection config" >&2
        exit 1
      fi

      owner="$(stat -c '%u:%g' "$STATE_DIR")"
      printf '%s' "$uuid" > "$UUID_FILE"
      printf '%s' "$token" > "$TOKEN_FILE"
      # preStart (replace-secret render) runs as the unit's DynamicUser —
      # it can only read files the state-dir owner owns.
      chown "$owner" "$UUID_FILE" "$TOKEN_FILE"
      chmod 0400 "$UUID_FILE" "$TOKEN_FILE"
      echo "provision: connection identity written (uuid ${"uuid:0:8"}…)"
    '';
  };

  oidcSetupScript = pkgs.writeShellApplication {
    name = "forgejo-oidc-setup";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.gawk
      pkgs.util-linux
      pkgs.curl
    ];
    text = ''
      set -euo pipefail

      runuser() { shift 2; shift; "$@"; }

      FORGEJO=${lib.getExe forgejoPkg}
      WORK_DIR=${stateDir}
      CLIENT_ID="forgejo"
      AUTH_NAME="PocketID"
      DISCOVERY_URL="https://auth.${config.networking.domain}/.well-known/openid-configuration"

      echo "=== Forgejo OIDC Setup ==="

      for _ in $(seq 1 30); do
        curl -sf -o /dev/null "${forgejoUrl}/" && break
        sleep 2
      done

      CLIENT_SECRET="$(cat "$CREDENTIALS_DIRECTORY/forgejo-oidc-client-secret")"

      EXISTING_ID=$(runuser -u forgejo -- \
        env FORGEJO_WORK_DIR="$WORK_DIR" \
        "$FORGEJO" admin auth list 2>/dev/null \
        | grep "$AUTH_NAME" | awk '{print $1}' || true)

      if [ -n "$EXISTING_ID" ]; then
        echo "Updating OAuth2 auth source '$AUTH_NAME' (id=$EXISTING_ID)..."
        runuser -u forgejo -- \
          env FORGEJO_WORK_DIR="$WORK_DIR" \
          "$FORGEJO" admin auth update-oauth \
            --id "$EXISTING_ID" \
            --name "$AUTH_NAME" \
            --provider "openidConnect" \
            --key "$CLIENT_ID" \
            --secret "$CLIENT_SECRET" \
            --auto-discover-url "$DISCOVERY_URL" \
            --scopes "openid profile email" \
            --skip-local-2fa
      else
        echo "Creating OAuth2 auth source '$AUTH_NAME'..."
        runuser -u forgejo -- \
          env FORGEJO_WORK_DIR="$WORK_DIR" \
          "$FORGEJO" admin auth add-oauth \
            --name "$AUTH_NAME" \
            --provider "openidConnect" \
            --key "$CLIENT_ID" \
            --secret "$CLIENT_SECRET" \
            --auto-discover-url "$DISCOVERY_URL" \
            --scopes "openid profile email" \
            --skip-local-2fa
      fi

      echo "✓ OIDC auth source '$AUTH_NAME' configured."
    '';
  };

  addKeysScript = pkgs.writeShellApplication {
    name = "forgejo-ssh-keys";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
      pkgs.coreutils
      pkgs.sqlite
      # gawk 2026-11-12: line 46 keys-sync path (`awk '{print $2}'` over the
      # authorized_keys blob) died exit-127 "awk: command not found" on the
      # first run that reached it (the f4a03c0 deploy's post-switch battery
      # caught it — earlier runs never hit the differing-keys branch).
      pkgs.gawk
    ];
    text = ''
      set -euo pipefail

      TOKEN_FILE="${stateDir}/.admin-token.env"
      FORGEJO_TOKEN=""
      if [ -f "$TOKEN_FILE" ]; then
        FORGEJO_TOKEN=$(grep -E '^FORGEJO_TOKEN=[0-9a-f]{40}$' "$TOKEN_FILE" 2>/dev/null | cut -d= -f2 || true)
      fi

      if [[ -z "$FORGEJO_TOKEN" ]]; then
        echo "Error: FORGEJO_TOKEN not found in $TOKEN_FILE"
        exit 1
      fi

      KEYS_FILE=${lib.escapeShellArg (pkgs.writeText "forgejo-ssh-keys.json" (builtins.toJSON cfg.sshKeys))}
      EMAILS_FILE=${lib.escapeShellArg (pkgs.writeText "forgejo-user-emails.json" (builtins.toJSON cfg.userEmails))}

      existing_keys=$(mktemp)
      trap 'rm -f "$existing_keys"' EXIT

      for user in $(jq -r 'keys[]' "$KEYS_FILE"); do
        echo "Syncing SSH keys for Forgejo user: $user"

        curl -sf --compressed -H "Authorization: token $FORGEJO_TOKEN" \
          "${forgejoUrl}/api/v1/users/$user/keys" > "$existing_keys"

        mapfile -t keys < <(jq -r --arg user "$user" '.[$user][]' "$KEYS_FILE")

        for key in "''${keys[@]}"; do
          [[ -z "$key" ]] && continue

          # Dedup by key BLOB (second field), never by exact string: the
          # forge stores keys comment-stripped, so an authorized_keys line
          # carrying a comment never string-matches its stored twin and the
          # add would 422 ("Key content has been used as non-deploy key",
          # found 2026-11-11). And never `jq -e '.[] | select(...)'` for
          # existence: select-no-match still exits 0 (jq -e keys on the
          # LAST OUTPUT VALUE and zero outputs is not 4), so the select
          # shape answers "exists" to EVERYTHING.
          key_blob=$(echo "$key" | awk '{print $2}')
          if [ "$(jq --arg blob "$key_blob" 'any(.[]; (.key | split(" ")[1] // "") == $blob)' "$existing_keys")" = "true" ]; then
            echo "  ✓ Key already exists"
            continue
          fi

          title="nix-declared"
          response=$(curl -s --compressed -w "\n%{http_code}" \
            -X POST \
            -H "Authorization: token $FORGEJO_TOKEN" \
            -H "Content-Type: application/json" \
            "${forgejoUrl}/api/v1/admin/users/$user/keys" \
            -d "$(jq -n --arg key "$key" --arg title "$title" '{key: $key, title: $title}')")

          http_code=$(echo "$response" | tail -n1)
          body=$(echo "$response" | sed '$d')

          if [[ "$http_code" == "200" || "$http_code" == "201" ]]; then
            echo "  ✓ Added key"
          else
            echo "  ✗ Failed to add key (HTTP $http_code): $body"
            exit 1
          fi
        done
      done

      # The forge verifies signed commits by resolving the COMMITTER EMAIL to
      # an account (an activated email_address row) BEFORE any key is
      # consulted — an email missing from the account renders every
      # SSH-signed commit "No known key found for this signature in
      # database" even when the signing key is registered and verified
      # (webphone-android, 2026-11-11). Forgejo 15 has NO API to add emails
      # (the admin route allows GET/DELETE only — POST 405s, probed
      # 2026-11-11), so missing rows are INSERTed directly in the forge DB:
      # activated, never primary. Emails are only ever ADDED here; removal
      # (and the primary address) stays a manual account-settings decision.
      DB="${stateDir}/data/forgejo.db"
      for user in $(jq -r 'keys[]' "$EMAILS_FILE"); do
        echo "Syncing commit emails for Forgejo user: $user"

        user_id=$(curl -sf --compressed -H "Authorization: token $FORGEJO_TOKEN" \
          "${forgejoUrl}/api/v1/users/$user" | jq -r '.id')
        if ! [[ "$user_id" =~ ^[0-9]+$ ]]; then
          echo "  ✗ Could not resolve forge user id for '$user' (got: '$user_id')"
          exit 1
        fi

        mapfile -t emails < <(jq -r --arg user "$user" '.[$user][]' "$EMAILS_FILE")

        for email in "''${emails[@]}"; do
          [[ -z "$email" ]] && continue
          if [[ "$email" == *"'"* ]]; then
            echo "  ✗ Email contains a quote, refusing to interpolate: $email"
            exit 1
          fi

          state=$(sqlite3 -cmd '.timeout 5000' "$DB" "SELECT CASE WHEN EXISTS (SELECT 1 FROM email_address WHERE lower_email = lower('$email')) THEN 'present' ELSE 'missing' END;")
          if [ "$state" = "present" ]; then
            echo "  ✓ Email already exists: $email"
            continue
          fi

          sqlite3 -cmd '.timeout 5000' "$DB" "INSERT INTO email_address (uid, email, lower_email, is_activated, is_primary) SELECT $user_id, '$email', lower('$email'), 1, 0 WHERE NOT EXISTS (SELECT 1 FROM email_address WHERE lower_email = lower('$email'));"
          state=$(sqlite3 -cmd '.timeout 5000' "$DB" "SELECT CASE WHEN EXISTS (SELECT 1 FROM email_address WHERE lower_email = lower('$email')) THEN 'present' ELSE 'missing' END;")
          if [ "$state" = "present" ]; then
            echo "  ✓ Added email (activated): $email"
          else
            echo "  ✗ Failed to add email: $email"
            exit 1
          fi
        done
      done

      # The verified-flag gate: the forge's commit-signature verification
      # (services/asymkey/commit.go parseCommitWithSSHSignature) skips
      # public_key rows with verified=false, and the flag flips ONLY via
      # the web UI's token-signing challenge (models/asymkey/
      # ssh_key_verify.go VerifySSHKey) — no API or CLI exposes a setter,
      # so declared fingerprints (services.forgejo.verifiedSigningKeys)
      # are converged directly in the forge DB. Fingerprints are globally
      # unique in public_key (one key = at most one account), so the
      # UPDATE needs no user join. A fingerprint matching no row is DRIFT
      # (declared key not registered) — WARN, not fail: the keys/emails
      # phases above own existence.
      VERIFIED_FILE=${lib.escapeShellArg (pkgs.writeText "forgejo-verified-signing-keys.json" (builtins.toJSON cfg.verifiedSigningKeys))}

      for user in $(jq -r 'keys[]' "$VERIFIED_FILE"); do
        echo "Marking signing keys verified for Forgejo user: $user"
        mapfile -t fps < <(jq -r --arg user "$user" '.[$user][]' "$VERIFIED_FILE")
        for fp in "''${fps[@]}"; do
          [[ -z "$fp" ]] && continue
          if ! [[ "$fp" =~ ^SHA256:[A-Za-z0-9+/]+=*$ ]]; then
            echo "  ✗ Malformed fingerprint (expected SHA256:<base64>): $fp" >&2
            exit 1
          fi
          sqlite3 -cmd '.timeout 5000' "$DB" "UPDATE public_key SET verified=1 WHERE fingerprint='$fp';"
          STATE=$(sqlite3 -cmd '.timeout 5000' "$DB" "SELECT CASE WHEN EXISTS (SELECT 1 FROM public_key WHERE fingerprint='$fp' AND verified=1) THEN 'verified' ELSE 'not-registered' END;")
          if [ "$STATE" = "verified" ]; then
            echo "  ✓ Signing key verified: $fp"
          else
            echo "  WARN: fingerprint not registered on the forge: $fp" >&2
          fi
        done
      done
    '';
  };
}
