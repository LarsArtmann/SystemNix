# Runbook: docs/services/pocket-id.md
# Pocket ID: passkey-only OIDC provider replacing Authelia
# Declaratively provisions admin user, OIDC clients, and avatar
_: {
  flake.nixosModules.pocket-id =
    {
      config,
      lib,
      pkgs,
      options,
      ...
    }:
    let
      cfg = config.services.pocket-id-config;
      inherit (config.networking) domain;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        serviceOneshotDefaults
        onFailure
        serviceTypes
        ports
        mkSecretCheck
        ;
      pocketIdPort = cfg.port;
      inherit (cfg) metricsPort;

      dataDir = config.services.pocket-id.dataDir;
      clientSecretsDir = "${dataDir}/client-secrets";
      apiUrl = "http://127.0.0.1:${toString pocketIdPort}";
      pocketIdBackupDir = "/mnt/pool/backups/pocket-id";

      checkEncryptionKey = mkSecretCheck pkgs {
        name = "pocket-id-encryption-key";
        secretPath = config.sops.secrets.pocket_id_encryption_key.path;
        message = "pocket-id: ENCRYPTION_KEY is missing or empty (${config.sops.secrets.pocket_id_encryption_key.path})\n  Run: just auth-bootstrap";
      };

      checkStaticApiKey = mkSecretCheck pkgs {
        name = "pocket-id-static-api-key";
        secretPath = config.sops.secrets.pocket_id_static_api_key.path;
        message = "pocket-id: STATIC_API_KEY is missing or empty (${config.sops.secrets.pocket_id_static_api_key.path})\n  Run: just auth-bootstrap";
      };

      # Defense-in-depth: clear stale SQLite WAL/SHM files left by crash-looping
      # instances. Originally added for the francis SQLITE_BUSY cascade in v2.10.0.
      # Pocket ID 2.12.0 includes francis v0.1.0-beta.17+ which fixes the crash-loop,
      # but clearing stale WAL on startup is harmless and protects against any future
      # unclean shutdown (OOM, WDT reset, power loss).
      clearStaleWal = pkgs.writeShellApplication {
        name = "pocket-id-clear-stale-wal";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          rm -f "${dataDir}/data/pocket-id.db-wal" "${dataDir}/data/pocket-id.db-shm" 2>/dev/null || true
        '';
      };

      # regenerateSecretsFor stale-list guard: a list entry that survives
      # past its one intended deploy must fail the provision run LOUDLY
      # instead of silently re-rotating the secret on every subsequent run
      # (the 2026-08-22 dnsblockd LoadCredential-desync class). The script
      # body lives in scripts/ so flake/parts/checks/selftests.nix runs the
      # REAL artifact (never trust a test that greps its own copy).
      regenerateGuard = pkgs.writeShellApplication {
        name = "pocket-id-regenerate-guard";
        runtimeInputs = [ pkgs.coreutils ];
        text = builtins.readFile ../../../scripts/pocket-id-regenerate-guard.sh;
      };

      # A client secret file holds the secret and nothing else. The
      # provisioner and the auto-rotation wrote every file with a trailing
      # newline until 2026-12-23, and systemd hands a LoadCredential's bytes
      # as they are: oauth2-proxy, which reads its client secret file with
      # os.ReadFile at use time, sent that newline as part of the secret, and
      # Pocket ID (bcrypt over the exact bytes) answered invalid_client at
      # the token exchange: every client outside the LAN landed on the
      # forward-auth error page while the unit was healthy. The provisioner
      # runs this over its secrets directory before every other step, so a
      # file written before the fix or restored from an old backup cannot
      # keep the newline. The body lives in scripts/ like the guard above,
      # so the selftest runs the REAL artifact.
      secretTrim = pkgs.writeShellApplication {
        name = "pocket-id-secret-trim";
        runtimeInputs = [ pkgs.coreutils ];
        text = builtins.readFile ../../../scripts/pocket-id-secret-trim.sh;
      };

      # Scheduled OIDC client secret auto-rotation: rotates stale clients
      # via the multi-secret API, atomically rewrites the secret file, then
      # restarts consumer units (the deploy.sh secret-bridge orderings,
      # declaratively mapped via services.pocket-id-config.autoRotation).
      autoRotateScript = pkgs.writeShellApplication {
        name = "pocket-id-auto-rotate";
        runtimeInputs = [
          pkgs.curl
          pkgs.jq
          pkgs.coreutils
          pkgs.util-linux
          pkgs.systemd
        ];
        text = builtins.readFile ../../../scripts/pocket-id-auto-rotate.sh;
      };

      provisionScript = pkgs.writeShellApplication {
        name = "pocket-id-provision";
        runtimeInputs = [
          pkgs.curl
          pkgs.jq
          pkgs.coreutils
        ];
        text = ''
          set -euo pipefail

          API_URL="${apiUrl}"
          API_KEY_FILE="${config.sops.secrets.pocket_id_static_api_key.path}"
          API_KEY="$(cat "$API_KEY_FILE")"
          CLIENT_SECRETS_DIR="${clientSecretsDir}"

          mkdir -p "$CLIENT_SECRETS_DIR"
          chown pocket-id:pocket-id "$CLIENT_SECRETS_DIR"
          chmod 750 "$CLIENT_SECRETS_DIR"

          # Before anything reads a secret: every file of the directory holds
          # the secret alone (no trailing newline). Files written before
          # 2026-12-23 ended in one; see secretTrim above.
          ${lib.getExe secretTrim} "$CLIENT_SECRETS_DIR"

          echo "=== Pocket ID Provisioning ==="

          # ── Helper: authenticated API call ──
          api_get() {
            local path="$1"
            local resp
            resp=$(curl -s --compressed --max-time 10 --retry 3 --retry-delay 2 --retry-all-errors -H "X-API-Key: $API_KEY" "$API_URL$path" 2>&1) || true
            echo "$resp"
          }

          api_put() {
            local path="$1"
            local body="$2"
            curl -s --compressed --max-time 30 --retry 3 --retry-delay 2 -w '\n%{http_code}' -X PUT -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" \
              -d "$body" "$API_URL$path" 2>&1 || true
          }

          api_post() {
            local path="$1"
            local body="$2"
            curl -s --compressed --max-time 30 --retry 3 --retry-delay 2 -w '\n%{http_code}' -X POST -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" \
              -d "$body" "$API_URL$path" 2>&1 || true
          }

          api_delete() {
            local path="$1"
            curl -s --compressed --max-time 30 --retry 3 --retry-delay 2 -w '\n%{http_code}' -X DELETE -H "X-API-Key: $API_KEY" \
              "$API_URL$path" 2>&1 || true
          }

          # NOTE (Pocket ID 2.18, source-verified 2026-10-14): POST
          # /api/oidc/clients/{id}/secrets (PLURAL) ADDS a new active secret —
          # existing secrets stay valid. POST /api/oidc/clients DOES
          # auto-generate a secret (createdSecret in the 201 response) when
          # AutoCreateOIDCClientSecret is on (the 2.17+ multi-secret model);
          # that value must be treated as a live credential (see the redacted
          # echo below). The skip-if-exists check prevents adding a secret on
          # every provision run — BUT it also means a client RE-CREATE (row
          # lost across a Pocket ID crash-recovery, 2026-10-10) silently
          # orphans the secret file: the file's value dies with the old row
          # and nothing re-syncs it. Heal via provision.regenerateSecretsFor.
          # To force regeneration WITHOUT a redeploy: rm the file, then
          # `systemctl RESTART pocket-id-provision` (NOT `start` —
          # RemainAfterExit=true makes `start` a no-op on active service).
          # The secret file is load-bearing for services using systemd
          # LoadCredential (e.g. immich-server) — deleting it while the
          # consumer runs causes crash-loops.

          # ── Step 1: Admin User ──
          ADMIN_USERNAME="${cfg.provision.adminUser.username}"
          ADMIN_EMAIL="${cfg.provision.adminUser.email}"
          ADMIN_FIRST="${cfg.provision.adminUser.firstName}"
          ADMIN_LAST="${cfg.provision.adminUser.lastName}"

          echo "Checking for admin user: $ADMIN_USERNAME..."
          ALL_USERS=$(api_get "/api/users?pagination%5Blimit%5D=100")
          echo "  Users API response: $(echo "$ALL_USERS" | head -c 200)"
          ADMIN_USER_ID=$(echo "$ALL_USERS" | jq -r '.data[] | select(.username == "'"$ADMIN_USERNAME"'") | .id // empty' 2>/dev/null | head -1) || true

          if [ -n "$ADMIN_USER_ID" ]; then
            echo "  Admin user '$ADMIN_USERNAME' already exists (ID: $ADMIN_USER_ID)."
          else
            echo "  Creating admin user: $ADMIN_USERNAME"
            USER_JSON=$(jq -n \
              --arg username "$ADMIN_USERNAME" \
              --arg email "$ADMIN_EMAIL" \
              --arg firstName "$ADMIN_FIRST" \
              --arg lastName "$ADMIN_LAST" \
              '{
                username: $username,
                email: $email,
                firstName: $firstName,
                lastName: $lastName,
                isAdmin: true
              }')

            CREATE_RESPONSE=$(api_post "/api/users" "$USER_JSON")
            HTTP_CODE=$(echo "$CREATE_RESPONSE" | tail -1)
            RESPONSE_BODY=$(echo "$CREATE_RESPONSE" | sed '$d')
            echo "  API response (HTTP $HTTP_CODE): $RESPONSE_BODY"
            ADMIN_USER_ID=$(echo "$RESPONSE_BODY" | jq -r '.id // empty' 2>/dev/null || true)

            if [ -n "$ADMIN_USER_ID" ]; then
              echo "  Created admin user with ID: $ADMIN_USER_ID"
            elif echo "$RESPONSE_BODY" | grep -qi "already in use"; then
              echo "  User already exists (race), fetching ID..."
              ALL_USERS2=$(api_get "/api/users?pagination%5Blimit%5D=100")
              echo "  Users response: $(echo "$ALL_USERS2" | head -c 200)"
              ADMIN_USER_ID=$(echo "$ALL_USERS2" | jq -r '.data[] | select(.username == "'"$ADMIN_USERNAME"'") | .id // empty' 2>/dev/null | head -1) || true
              if [ -z "$ADMIN_USER_ID" ]; then
                echo "  ERROR: User exists but could not fetch ID" >&2
                exit 1
              fi
            else
              echo "  ERROR: Failed to create admin user (HTTP $HTTP_CODE). Response: $RESPONSE_BODY" >&2
              exit 1
            fi
          fi

          # ── Step 2: Avatar ──
          AVATAR_FILE="${cfg.provision.avatarFile}"
          if [ -f "$AVATAR_FILE" ] && [ -n "$ADMIN_USER_ID" ]; then
            echo "Checking avatar..."
            AVATAR_RESPONSE=$(curl -s --max-time 10 -o /dev/null -w '%{http_code}' -X PUT \
              -H "X-API-Key: $API_KEY" \
              -F "file=@$AVATAR_FILE" \
              "$API_URL/api/users/$ADMIN_USER_ID/profile-picture" 2>&1 || true)

            if [ "$AVATAR_RESPONSE" = "200" ] || [ "$AVATAR_RESPONSE" = "204" ]; then
              echo "  Avatar uploaded successfully."
            else
              echo "  Avatar upload response: $AVATAR_RESPONSE"
            fi
          fi

          # ── Helper: upload client logo ──
          upload_logo() {
            local client_id="$1"
            local logo_file="$2"

            if [ -z "$logo_file" ] || [ "$logo_file" = "null" ]; then
              return 0
            fi

            if [ ! -f "$logo_file" ]; then
              echo "  WARNING: Logo file not found: $logo_file" >&2
              return 0
            fi

            echo "  Uploading logo for client $client_id..."
            LOGO_RESPONSE=$(curl -s --max-time 10 -o /dev/null -w '%{http_code}' -X POST \
              -H "X-API-Key: $API_KEY" \
              -F "file=@$logo_file" \
              "$API_URL/api/oidc/clients/$client_id/logo" 2>&1 || true)

            if [ "$LOGO_RESPONSE" = "200" ] || [ "$LOGO_RESPONSE" = "204" ]; then
              echo "  Logo uploaded successfully."
            else
              echo "  Logo upload response: $LOGO_RESPONSE"
            fi
          }

          # ── Step 3: OIDC Clients ──
          ${lib.concatMapStringsSep "\n" (
            client:
            let
              logoPath = if client.logoFile != null then toString client.logoFile else "";
              clientAttrs = {
                inherit (client) name;
                inherit (client) callbackURLs;
                logoutCallbackURLs = client.logoutCallbackURLs or [ ];
                inherit (client) isPublic;
                inherit (client) pkceEnabled;
                requiresReauthentication = client.requiresReauthentication or false;
              }
              // lib.optionalAttrs (client.launchURL or null != null) {
                inherit (client) launchURL;
              };
              createAttrs = clientAttrs // {
                id = client.clientId;
              };
            in
            ''
              echo "Checking OIDC client: ${client.name}..."
              ALL_CLIENTS=$(api_get "/api/oidc/clients?pagination%5Blimit%5D=100")
              echo "  Clients API response: $(echo "$ALL_CLIENTS" | head -c 200)"
              EXISTING_CLIENT=$(echo "$ALL_CLIENTS" | jq -r '.data[] | select(.id == "${client.clientId}") | .id // empty' 2>/dev/null | head -1) || true

              if [ -n "$EXISTING_CLIENT" ]; then
                echo "  Client '${client.name}' already exists (ID: $EXISTING_CLIENT). Updating..."
                UPDATE_RESPONSE=$(api_put "/api/oidc/clients/$EXISTING_CLIENT" '${builtins.toJSON clientAttrs}')
                HTTP_CODE=$(echo "$UPDATE_RESPONSE" | tail -1)
                RESPONSE_BODY=$(echo "$UPDATE_RESPONSE" | sed '$d')
                if [ "$HTTP_CODE" = "200" ]; then
                  echo "  Client '${client.name}' updated successfully."
                else
                  echo "  WARNING: Update failed (HTTP $HTTP_CODE): $RESPONSE_BODY" >&2
                fi
                CLIENT_ID="$EXISTING_CLIENT"
              else
                echo "  Creating OIDC client: ${client.name}"
                CREATE_RESPONSE=$(api_post "/api/oidc/clients" '${builtins.toJSON createAttrs}')
                # createdSecret is a LIVE credential — echo it REDACTED (the
                # 2026-10-10 run echoed three raw values into the journal;
                # one stayed active for days).
                echo "  Client create response: $(echo "$CREATE_RESPONSE" | sed '$d' | jq -c 'del(.createdSecret)' 2>/dev/null || echo 'unparseable — redacted')"
                HTTP_CODE=$(echo "$CREATE_RESPONSE" | tail -1)
                RESPONSE_BODY=$(echo "$CREATE_RESPONSE" | sed '$d')
                CLIENT_ID=$(echo "$RESPONSE_BODY" | jq -r '.id // empty' 2>/dev/null || true)

                if echo "$RESPONSE_BODY" | grep -qi "already exists"; then
                  echo "  Client '${client.name}' created in race, re-fetching..."
                  ALL_CLIENTS2=$(api_get "/api/oidc/clients?pagination%5Blimit%5D=100")
                  CLIENT_ID=$(echo "$ALL_CLIENTS2" | jq -r '.data[] | select(.id == "${client.clientId}") | .id // empty' 2>/dev/null | head -1) || true
                elif [ -z "$CLIENT_ID" ]; then
                  # POST may have succeeded server-side despite a curl timeout
                  # (SQLite SQLITE_BUSY contention can make writes take 10-15s).
                  # Wait briefly, then re-fetch before declaring failure.
                  echo "  WARNING: Create returned no client ID (HTTP $HTTP_CODE). Re-fetching in case of timeout..."
                  sleep 5
                  ALL_CLIENTS2=$(api_get "/api/oidc/clients?pagination%5Blimit%5D=100")
                  CLIENT_ID=$(echo "$ALL_CLIENTS2" | jq -r '.data[] | select(.id == "${client.clientId}") | .id // empty' 2>/dev/null | head -1) || true
                  if [ -n "$CLIENT_ID" ]; then
                    echo "  Client '${client.name}' was created despite timeout (ID: $CLIENT_ID)."
                  else
                    echo "  ERROR: Failed to create client '${client.name}'. Response: $RESPONSE_BODY" >&2
                    exit 1
                  fi
                else
                  echo "  Created client '${client.name}' with ID: $CLIENT_ID"
                fi
              fi

              # Upload logo if configured
              upload_logo "$CLIENT_ID" "${logoPath}"

              # Generate client secret — only when the file is missing.
              # Pocket ID's multi-secret API (current): POST /secrets (PLURAL)
              # with an OPTIONAL body, 201 returns {secret: ...} exactly once.
              # The old singular /secret route 404s — every NEW client created
              # after the pocket-id bump silently got no secret (live 2026-09-02:
              # Paperless provisioned, secret generation failed every run).
              # Public clients (PKCE, no secret — the OpenCloud trio) must
              # NOT reach the secrets API: Pocket ID rejects secret creation
              # for public clients with 400 validation_failed (live
              # 2026-10-28), which exited the whole provisioner before ANY
              # later client in the loop was processed. A stale secret file
              # from an earlier confidential era is a dead credential — prune it.
              SECRET_FILE="$CLIENT_SECRETS_DIR/${client.clientId}"
              ${lib.optionalString client.isPublic ''
                if [ -f "$SECRET_FILE" ] && [ -s "$SECRET_FILE" ]; then
                  rm -f "$SECRET_FILE"
                  echo "  Removed stale secret file for public client (PKCE-only)."
                else
                  echo "  Public client — no secret needed (PKCE-only)."
                fi
              ''}
              ${lib.optionalString (!client.isPublic) ''
                OLD_SECRET_IDS=""
                ${lib.optionalString (builtins.elem client.clientId cfg.provision.regenerateSecretsFor) ''
                  # Force regeneration = REPLACE the client's whole secret set:
                  # delete the file so the skip-if-exists check below falls
                  # through to POST /secrets, then prune every secret that
                  # existed BEFORE the rotation (the new POST /secrets value is
                  # the only survivor). Without the prune an old secret keeps
                  # authenticating forever on the 2.17+ multi-secret model —
                  # and any previously leaked value stays live. Only after the
                  # stale-list guard: a list entry that survives past its one
                  # intended deploy must fail LOUDLY, not re-rotate silently
                  # on every subsequent run (dnsblockd 2026-08-22
                  # LoadCredential-desync class).
                  if [ -f "$SECRET_FILE" ]; then
                    if ! ${lib.getExe regenerateGuard} "$SECRET_FILE" "${client.clientId}" "${toString cfg.provision.regenerateGuardWindowHours}"; then
                      exit 1
                    fi
                    echo "  Force-regenerating secret (listed in regenerateSecretsFor)..."
                    OLD_SECRET_IDS=$(api_get "/api/oidc/clients?pagination%5Blimit%5D=100" | jq -r --arg cid "${client.clientId}" '.data[] | select(.id == $cid) | .credentials.secrets[]?.id' 2>/dev/null | tr '\n' ' ' | sed 's/ $//')
                    rm -f "$SECRET_FILE"
                  fi
                ''}
                if [ -f "$SECRET_FILE" ] && [ -s "$SECRET_FILE" ]; then
                  echo "  Secret file already exists."
                else
                  echo "  Generating client secret..."
                  SECRET_RESPONSE=$(curl -s --compressed --max-time 30 -X POST \
                    -H "X-API-Key: $API_KEY" \
                    "$API_URL/api/oidc/clients/$CLIENT_ID/secrets" 2>&1 || true)
                  CLIENT_SECRET=$(echo "$SECRET_RESPONSE" | jq -r '.secret // empty' 2>/dev/null || true)

                  if [ -n "$CLIENT_SECRET" ]; then
                    # Atomic write: a guard kill between truncate and write would
                    # leave a TRUNCATED secret that crash-loops the consumer
                    # (near-miss during the 2026-09-29 storm night — the
                    # memory-emergency-guard kills units under IO pressure).
                    # mktemp (0600) + mv in the same dir = same-fs rename; readers
                    # see the old or the new secret, never a partial one.
                    # The file holds the secret alone: no trailing newline,
                    # which systemd's LoadCredential and a reader that does
                    # not trim would send as part of the secret.
                    TMP_SECRET="$(mktemp "$CLIENT_SECRETS_DIR/.secret.${client.clientId}.XXXXXX")"
                    printf '%s' "$CLIENT_SECRET" > "$TMP_SECRET"
                    chmod 640 "$TMP_SECRET"
                    chown pocket-id:pocket-id "$TMP_SECRET"
                    mv -f "$TMP_SECRET" "$SECRET_FILE"
                    echo "  Secret written to $SECRET_FILE"
                    if [ -n "$OLD_SECRET_IDS" ]; then
                      for SID in $OLD_SECRET_IDS; do
                        PRUNE_CODE=$(api_delete "/api/oidc/clients/$CLIENT_ID/secrets/$SID" | tail -1)
                        case "$PRUNE_CODE" in
                          200|204|404) echo "  Pruned pre-rotation secret $SID (HTTP $PRUNE_CODE).";;
                          *) echo "  WARNING: prune of pre-rotation secret $SID returned HTTP $PRUNE_CODE — it remains ACTIVE" >&2;;
                        esac
                      done
                    fi
                  else
                    echo "  ERROR: Failed to generate secret for '${client.name}' — consumer service will crash-loop" >&2
                    exit 1
                  fi
                fi
              ''}
            ''
          ) (cfg.provision.oidcClients ++ cfg.provision.extraOidcClients)}

          # ── Step 4: User groups (the `groups` claim) ──
          # Create each declared group and sync its membership. PUT
          # /user-groups/{id}/users REPLACES the whole member list, so
          # memberUsernames is authoritative and converges on every run. A
          # declared member that does not resolve to a Pocket ID user fails
          # the unit loudly (a silently empty group would fail every role
          # mapping closed).
          ${lib.concatMapStringsSep "\n" (grp: ''
            echo "Checking user group: ${grp.name}..."
            ALL_GROUPS=$(api_get "/api/user-groups?pagination%5Blimit%5D=100")
            GROUP_ID=$(echo "$ALL_GROUPS" | jq -r '.data[] | select(.name == "${grp.name}") | .id // empty' 2>/dev/null | head -1) || true
            if [ -n "$GROUP_ID" ]; then
              echo "  Group '${grp.name}' already exists (ID: $GROUP_ID)."
            else
              echo "  Creating user group: ${grp.name}"
              CREATE_GROUP_RESPONSE=$(api_post "/api/user-groups" '${
                builtins.toJSON { inherit (grp) name friendlyName; }
              }')
              HTTP_CODE=$(echo "$CREATE_GROUP_RESPONSE" | tail -1)
              RESPONSE_BODY=$(echo "$CREATE_GROUP_RESPONSE" | sed '$d')
              GROUP_ID=$(echo "$RESPONSE_BODY" | jq -r '.id // empty' 2>/dev/null || true)
              if [ -z "$GROUP_ID" ]; then
                echo "  ERROR: Failed to create group '${grp.name}' (HTTP $HTTP_CODE): $RESPONSE_BODY" >&2
                exit 1
              fi
              echo "  Created group '${grp.name}' (ID: $GROUP_ID)."
            fi

            MEMBER_IDS_JSON="[]"
            ${lib.concatMapStrings (un: ''
              GROUP_USERS=$(api_get "/api/users?pagination%5Blimit%5D=100")
              MEMBER_ID=$(echo "$GROUP_USERS" | jq -r --arg un "${un}" '.data[] | select(.username == $un) | .id // empty' 2>/dev/null | head -1) || true
              if [ -z "$MEMBER_ID" ]; then
                echo "  ERROR: declared member '${un}' of group '${grp.name}' not found in Pocket ID" >&2
                exit 1
              fi
              MEMBER_IDS_JSON=$(echo "$MEMBER_IDS_JSON" | jq -c --arg id "$MEMBER_ID" '. + [$id]')
            '') grp.memberUsernames}
            GROUP_BODY=$(jq -n --argjson ids "$MEMBER_IDS_JSON" '{userIds: $ids}')
            PUT_GROUP_RESPONSE=$(api_put "/api/user-groups/$GROUP_ID/users" "$GROUP_BODY")
            PUT_HTTP_CODE=$(echo "$PUT_GROUP_RESPONSE" | tail -1)
            if [ "$PUT_HTTP_CODE" = "200" ]; then
              echo "  Group '${grp.name}' membership synced: $MEMBER_IDS_JSON"
            else
              echo "  ERROR: Failed to sync members of '${grp.name}' (HTTP $PUT_HTTP_CODE): $(echo "$PUT_GROUP_RESPONSE" | sed '$d')" >&2
              exit 1
            fi
          '') cfg.provision.userGroups}

          echo "=== Pocket ID Provisioning Complete ==="
        '';
      };

      paperlessOidcClientOk =
        client:
        client.clientId == "paperless"
        && client.pkceEnabled
        && builtins.elem "https://paperless.${domain}/accounts/oidc/pocket-id/login/callback/" client.callbackURLs;
    in
    {
      options.services.pocket-id-config = {
        enable = lib.mkEnableOption "Pocket ID passkey OIDC provider with SystemNix configuration";
        port = serviceTypes.servicePort ports.pocket-id "Port for Pocket ID";
        metricsPort = serviceTypes.servicePort ports.pocket-id-metrics "Port for Pocket ID Prometheus metrics";

        smtp = {
          host = lib.mkOption {
            type = lib.types.str;
            default = "smtp.resend.com";
            description = "SMTP server host for sending emails";
          };
          port = lib.mkOption {
            type = lib.types.port;
            default = 465;
            description = "SMTP server port";
          };
          user = lib.mkOption {
            type = lib.types.str;
            default = "resend";
            description = "SMTP username for authentication";
          };
          from = lib.mkOption {
            type = lib.types.str;
            default = "noreply@${domain}";
            description = "From email address for outgoing emails";
          };
          tls = lib.mkOption {
            type = lib.types.enum [
              "none"
              "starttls"
              "tls"
            ];
            default = "tls";
            description = "SMTP TLS mode: tls = implicit TLS (port 465), starttls = explicit STARTTLS (port 587)";
          };
          skipSslVerify = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Skip SSL certificate verification for SMTP";
          };
        };

        provision = {
          enable = lib.mkEnableOption "automatic provisioning of admin user, OIDC clients, and avatar";
          adminUser = lib.mkOption {
            type = lib.types.submodule {
              options = {
                username = lib.mkOption {
                  type = lib.types.str;
                  description = "Admin username";
                };
                email = lib.mkOption {
                  type = lib.types.str;
                  description = "Admin email address";
                };
                firstName = lib.mkOption {
                  type = lib.types.str;
                  description = "Admin first name";
                };
                lastName = lib.mkOption {
                  type = lib.types.str;
                  description = "Admin last name";
                };
              };
            };
            description = "Admin user to create declaratively";
          };

          # User groups provisioned declaratively. These drive the `groups`
          # claim in ID tokens (emitted only when the client requests the
          # `groups` scope — see claims_service.go) so relying parties can map
          # IdP membership to local roles. Membership is AUTHORITATIVE: Pocket
          # ID's PUT /user-groups/{id}/users replaces the whole list, so
          # memberUsernames here is the single source of truth. A declared
          # member that does not exist fails the unit loudly — a silently
          # empty group would make every role mapping fail closed (demote),
          # which is easy to miss.
          userGroups = lib.mkOption {
            type = lib.types.listOf (
              lib.types.submodule {
                options = {
                  name = lib.mkOption {
                    type = lib.types.str;
                    description = "Group name exactly as it appears in the `groups` claim";
                  };
                  friendlyName = lib.mkOption {
                    type = lib.types.str;
                    description = "Human-readable name shown in the Pocket ID UI (2-50 chars)";
                  };
                  memberUsernames = lib.mkOption {
                    type = lib.types.listOf lib.types.str;
                    default = [ ];
                    description = "Pocket ID usernames that belong to the group (authoritative)";
                  };
                };
              }
            );
            default = [ ];
            description = "User groups to create and keep in sync (drives the OIDC `groups` claim)";
          };

          # Client type shared with services.integration.<name>.oidc — lives
          # in lib/types.nix (serviceTypes.oidcClients).
          oidcClients = serviceTypes.oidcClients // {
            default = [
              {
                name = "oauth2-proxy";
                clientId = "oauth2-proxy";
                callbackURLs = [ "https://auth.${domain}/oauth2/callback" ];
              }
              # Every other client moved to its owning module: registered via
              # services.integration.<name>.oidc (immich.nix, forgejo.nix,
              # gatus-config.nix, monitor365.nix, dns-blocker.nix, cv.nix,
              # paperless.nix, browser-history.nix, miniflux.nix) and lands
              # in provision.extraOidcClients below.
            ];
            description = "OIDC clients to create declaratively";
          };

          # Extension seam for services.integration registry fan-out: service
          # modules register their own client here instead of editing the
          # default list above. The provisioner iterates
          # oidcClients ++ extraOidcClients, so both stay one flow.
          extraOidcClients = serviceTypes.oidcClients // {
            description = "Additional OIDC clients from service modules (services.integration fan-out), appended after the default list";
          };

          avatarFile = lib.mkOption {
            type = lib.types.path;
            default = ../../../assets/avatar.png;
            description = "Path to avatar image to seed for admin user";
          };

          regenerateSecretsFor = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = ''
              Client IDs whose secrets should be force-regenerated on the next
              provision run. Use this to recover from client-secret file desync
              (stale file value that doesn't match Pocket ID's database — e.g.
              after a client row was re-created across a Pocket ID crash).
              Regeneration REPLACES the client's secret set: the pre-rotation
              secrets are pruned after the new one is written, so consumers
              MUST be restarted with the new value (the deploy's
              secret-bridge/restart ordering does this). Clear the list after
              a successful deploy to prevent unwanted secret rotation on
              subsequent provision runs.
            '';
          };

          # Guard for the list above: a surviving entry re-rotates on every
          # provision run and desyncs every consumer still holding the
          # previous secret. Inside the window a listed-but-fresh secret
          # FAILS the provision run with the fix in the message.
          regenerateGuardWindowHours = lib.mkOption {
            type = lib.types.ints.positive;
            default = 24;
            description = ''
              How long (hours) a regenerateSecretsFor entry stays guarded:
              if the client's secret file was regenerated within this window
              and the entry is still listed, the provision run fails loudly
              instead of re-rotating. Set -> deploy -> clear, within a day,
              is the intended lifecycle; the escape hatch for a genuine
              re-rotation is rm of the secret file + provision restart.
            '';
          };
        };

        # Scheduled rotation of stale OIDC client secrets — the automation
        # half of Secret Rotation Health (the hourly collector only
        # monitors). Dry-run default: review a window of
        # `journalctl -u pocket-id-auto-rotation` plans, then flip mode to
        # "apply". Each apply rotates at most maxPerRun clients (oldest
        # first) and restarts that client's consumer units via
        # clientConsumers — unit forms: "unit.service" (restart when
        # active) or "daemon@bridge:envfile" (restart bridge, then daemon
        # ONLY if the bridge actually re-rendered the env file — the cv
        # duplicate-opportunity trap, 2026-10-03).
        autoRotation = {
          enable = lib.mkEnableOption "scheduled OIDC client secret auto-rotation (stale-secret drain)";
          mode = lib.mkOption {
            type = lib.types.enum [
              "dry-run"
              "apply"
            ];
            default = "dry-run";
            description = ''
              dry-run plans and logs what WOULD rotate (plus
              secret_rotation_auto_pending metrics) without touching
              anything; apply rotates for real and bounces consumer units.
            '';
          };
          maxAgeDays = lib.mkOption {
            type = lib.types.ints.positive;
            default = 90;
            description = "Rotate a client secret once its file is older than this (matches the Secret Rotation Health threshold).";
          };
          maxPerRun = lib.mkOption {
            type = lib.types.ints.positive;
            default = 1;
            description = "Maximum clients rotated per run — bounds the blast radius (each rotation restarts that client's consumer units).";
          };
          clientConsumers = lib.mkOption {
            type = lib.types.attrsOf (lib.types.listOf lib.types.str);
            default = {
              oauth2-proxy = [ "oauth2-proxy.service" ];
              forgejo = [ "forgejo.service" ];
              gatus = [ "gatus.service" ];
              immich = [ "immich-server.service" ];
              monitor365 = [ "monitor365-server.service" ];
              miniflux = [ "miniflux.service" ];
              browser-history = [
                "browser-history@browser-history-oidc-setup:/var/lib/browser-history-oidc/oauth2-secrets.env"
              ];
              cv = [ "cv-server@cv-oidc-env:/var/lib/cv-oidc/client-secret.env" ];
              crm = [ "crm-server@crm-oidc-env:/var/lib/crm-oidc/client-secret.env" ];
              geometrikks = [ "geometrikks@geometrikks-oidc-env:/var/lib/geometrikks-oidc/oidc.env" ];
              paperless = [ "paperless-web@paperless-oidc-setup:/var/lib/paperless-oidc/pocket-id.env" ];
              dnsblockd = [ "dnsblockd@dnsblockd-oidc-secret:/var/lib/dnsblockd-oidc/client-secret.env" ];
              # LoadCredential reads the secret file at unit start: a plain restart reloads it.
              summit-planner = [ "summit-planner.service" ];
            };
            description = ''
              Client ID -> consumer units to restart after rotating that
              client's secret, mirroring the deploy.sh secret-bridge blocks
              (keys must match the clientId the secret FILE is named by).
              A stale client missing from this map is skipped loudly (flag
              via secret_rotation_auto_unmapped_clients) — rotating without
              a consumer restart desyncs the running daemon.
            '';
          };
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = !cfg.provision.enable || (config.sops.secrets ? pocket_id_static_api_key);
            message = "pocket-id: provision.enable requires pocket_id_static_api_key to be defined in sops secrets.\n  Generate one with: openssl rand -base64 32\n  Then add it to platforms/nixos/secrets/pocket-id.yaml";
          }
          {
            # Paperless is SSO-ONLY since 2026-09-02 (user decision: no
            # password logins): if this client registration drifts (wrong
            # callback, PKCE off, clientId renamed), every paperless login
            # breaks with NO fallback path. allauth's callback route is FIXED
            # at /accounts/oidc/<provider_id>/login/callback/ and both sides
            # run PKCE S256 (OAUTH_PKCE_ENABLED in the provider JSON written
            # by paperless-oidc-setup). Silent drift here is a full-auth
            # outage, so it must be an eval-time failure, not a runtime one.
            # Negative test (PROVEN 2026-09-03 — the extendModules eval recipe
            # below is DEPRECATED: it forces all assertion messages and hits
            # the sops-template owner=null coercion crash; use the
            # mutated-tree recipe instead):
            #   1. git archive HEAD | tar -x -C /tmp/t10; cd /tmp/t10
            #   2. Copy + `git add -f` the force-tracked gap (plain add -A
            #      skips ignore rules and eval dies on missing flake-source
            #      paths): diff the `git ls-files` sets vs the real repo —
            #      platforms/nixos/secrets/*, assets/avatar.png, .envrc,
            #      docs/reports/* — then commit.
            #   3. Mutate ONLY the client registration callback (line with
            #      `https://paperless.\${domain}/accounts/oidc/pocket-id/login/callback/`
            #      inside oidcClients' paperless default) — NOT the
            #      assertion's expected constant (same literal; a blanket sed
            #      mutates both and the test self-neutralizes, proven the
            #      hard way).
            #   4. nix flake check --no-build → "Failed assertions:" naming
            #      this message. Verified firing 2026-09-03.
            assertion =
              !cfg.provision.enable
              || !options ? services.paperless
              || !config.services.paperless.enable
              || builtins.any paperlessOidcClientOk (cfg.provision.oidcClients ++ cfg.provision.extraOidcClients);
            message = ''pocket-id: paperless is SSO-only but the paperless OIDC client registration is missing or malformed (expected clientId "paperless", pkceEnabled = true, exact callback "https://paperless.${domain}/accounts/oidc/pocket-id/login/callback/") — every paperless login would break with no fallback. Fix services.pocket-id-config.provision.oidcClients.'';
          }
          {
            # Auto-rotation POSTs to the provisioned clients with the static
            # API key — without provision.enable (and its sops key) it would
            # run with a missing key file and fail every run.
            assertion =
              !cfg.autoRotation.enable
              || (cfg.provision.enable && (config.sops.secrets ? pocket_id_static_api_key));
            message = "pocket-id: autoRotation.enable requires provision.enable and the pocket_id_static_api_key sops secret.";
          }
        ];

        services.pocket-id = {
          enable = true;
          settings = {
            APP_URL = "https://auth.${domain}";
            TRUST_PROXY = true;
            ANALYTICS_DISABLED = true;
            HOST = "127.0.0.1";
            PORT = toString pocketIdPort;
            METRICS_ENABLED = true;
            OTEL_EXPORTER_PROMETHEUS_HOST = "127.0.0.1";
            OTEL_EXPORTER_PROMETHEUS_PORT = toString metricsPort;
            OTEL_METRICS_EXPORTER = "prometheus";
            LOG_LEVEL = "info";
            VERSION_CHECK_DISABLED = true;
            AUDIT_LOG_RETENTION_DAYS = "90";
            # Explicit env-mode pin of Pocket ID's CIMD gate (default is also
            # "[]" = deny-all): keeps the no-CIMD decision load-bearing in the
            # module instead of relying on upstream defaults. See docs/agents/sso-dns.md,
            # SSO/OIDC section (decision 2026-09-17).
            CIMD_URL_ALLOWLIST = "[]";
            DB_CONNECTION_STRING = "data/pocket-id.db";
            # Bind the francis actor-host WebTransport (QUIC) server to localhost
            # only. Single-instance setup doesn't need P2P on 0.0.0.0:1414.
            ACTORS_HOST = "127.0.0.1";
            UPLOAD_PATH = "data/uploads";
            SMTP_HOST = cfg.smtp.host;
            SMTP_PORT = toString cfg.smtp.port;
            SMTP_USER = cfg.smtp.user;
            SMTP_FROM = cfg.smtp.from;
            SMTP_TLS = cfg.smtp.tls;
            SMTP_SKIP_SSL_VERIFY = cfg.smtp.skipSslVerify;
            # Pocket ID 2.x moved the application configuration into a DB-backed
            # actor. The SMTP_* env vars above are read ONLY when the UI config
            # is disabled (source-verified v2.14.0 appconfig/service.go
            # loadDbConfigFromEnv); otherwise the emailer fails with "SMTP host
            # is not configured" even though the env vars are set. This keeps
            # the Nix module the single source of truth and the SMTP password
            # out of the sqlite DB (and its backups).
            UI_CONFIG_DISABLED = true;
          };
          credentials = {
            ENCRYPTION_KEY = config.sops.secrets.pocket_id_encryption_key.path;
            SMTP_PASSWORD = config.sops.secrets.pocket_id_smtp_password.path;
          }
          // lib.optionalAttrs cfg.provision.enable {
            STATIC_API_KEY = config.sops.secrets.pocket_id_static_api_key.path;
          };
        };

        systemd = {
          tmpfiles.rules = [
            "d ${clientSecretsDir} 0750 pocket-id pocket-id -"
            "d ${pocketIdBackupDir} 0750 pocket-id pocket-id -"
          ];

          services = {
            pocket-id = {
              inherit onFailure;
              unitConfig = {
                StartLimitBurst = lib.mkForce 5;
                StartLimitIntervalSec = lib.mkForce 600;
              };
              serviceConfig = lib.mkMerge [
                (serviceDefaults { })
                (harden { MemoryMax = "1G"; })
                {
                  TimeoutStartSec = "180s";
                  Environment = [ "GOMEMLIMIT=768MiB" ];
                  ExecStartPre = [
                    "+${lib.getExe clearStaleWal}"
                    "+${lib.getExe checkEncryptionKey}"
                  ];
                  ExecStartPost = "${lib.getExe pkgs.curl} -sf --max-time 3 --retry 120 --retry-delay 1 --retry-all-errors http://127.0.0.1:${toString pocketIdPort}/healthz";
                }
                (lib.optionalAttrs cfg.provision.enable {
                  ExecStartPre = lib.mkForce [
                    "+${lib.getExe clearStaleWal}"
                    "+${lib.getExe checkEncryptionKey}"
                    "+${lib.getExe checkStaticApiKey}"
                  ];
                })
              ];
            };

            pocket-id-provision = lib.mkIf cfg.provision.enable {
              description = "Pocket ID Provisioning — admin user, OIDC clients, and avatar";
              after = [ "pocket-id.service" ];
              wants = [ "pocket-id.service" ];
              wantedBy = [ "pocket-id.service" ];
              inherit onFailure;
              restartTriggers = [ (lib.getExe provisionScript) ];
              path = [
                pkgs.curl
                pkgs.jq
                pkgs.coreutils
              ];
              serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
                User = "root";
              };
              preStart = ''
                ${pkgs.coreutils}/bin/timeout 120 ${pkgs.bash}/bin/bash -c 'until ${pkgs.curl}/bin/curl -sf http://127.0.0.1:${toString pocketIdPort}/healthz > /dev/null 2>&1; do sleep 2; done'
              '';
              script = ''
                ${lib.getExe provisionScript}
              '';
            };

            # Secret rotation health metrics — monitors OIDC client secret
            # file freshness. Alerts when any secret hasn't been rotated in >90d.
            pocket-id-secret-rotation = {
              description = "Pocket ID OIDC client secret rotation metrics";
              after = [ "pocket-id-provision.service" ];
              serviceConfig = {
                Type = "oneshot";
                ReadWritePaths = [ "/var/lib/prometheus-node-exporter/textfile_collectors" ];
              };
              script = ''
                OUT="/var/lib/prometheus-node-exporter/textfile_collectors/secret-rotation.prom"
                NOW="$(${pkgs.coreutils}/bin/date +%s)"
                MAX_AGE_DAYS=90
                ANY_STALE=0
                # Unique tmp per run (mktemp): a fixed .tmp name collides with
                # stale foreign-owned leftovers in the sticky 1777 textfile
                # dir (mail-relay 2026-09-02..06 outage class).
                TEMP="$(${pkgs.coreutils}/bin/mktemp "/var/lib/prometheus-node-exporter/textfile_collectors/secret-rotation.prom.XXXXXX")"
                ${pkgs.coreutils}/bin/chmod 644 "$TEMP"
                trap 'rm -f "$TEMP"' EXIT

                if [ -d "${clientSecretsDir}" ]; then
                  for f in "${clientSecretsDir}"/*; do
                    [ -f "$f" ] || continue
                    CLIENT="$(basename "$f")"
                    MTIME="$(${pkgs.coreutils}/bin/stat -c %Y "$f")"
                    AGE_DAYS=$(( (NOW - MTIME) / 86400 ))
                    STALE=0
                    [ "$AGE_DAYS" -gt "$MAX_AGE_DAYS" ] && STALE=1 && ANY_STALE=1
                    echo "secret_rotation_age_days{client=\"$CLIENT\"} $AGE_DAYS" >> "$TEMP"
                    echo "secret_rotation_stale{client=\"$CLIENT\"} $STALE" >> "$TEMP"
                  done
                fi

                echo "secret_rotation_all_fresh $([ "$ANY_STALE" -eq 0 ] && echo 1 || echo 0)" >> "$TEMP"
                mv "$TEMP" "$OUT"
              '';
            };

            # Scheduled auto-rotation — the automation half of Secret
            # Rotation Health. Dry-run by default; flip
            # services.pocket-id-config.autoRotation.mode to "apply" after
            # reviewing a window of dry-run plans. Runs as root UNHARDENED,
            # mirroring pocket-id-provision: the script chowns secret files
            # to pocket-id and restarts arbitrary consumer units, both of
            # which a capability-trimmed bounding set would break.
            pocket-id-auto-rotation = lib.mkIf cfg.autoRotation.enable {
              description = "Pocket ID OIDC client secret auto-rotation";
              after = [ "pocket-id.service" ];
              wants = [ "pocket-id.service" ];
              inherit onFailure;
              restartTriggers = [ (lib.getExe autoRotateScript) ];
              serviceConfig = {
                Type = "oneshot";
                User = "root";
                TimeoutStartSec = "20min";
                RuntimeDirectory = "pocket-id-auto-rotation";
                ReadWritePaths = [
                  clientSecretsDir
                  "/var/lib/prometheus-node-exporter/textfile_collectors"
                ];
              };
              script = ''
                ${lib.getExe autoRotateScript} \
                  "${cfg.autoRotation.mode}" \
                  "${config.sops.secrets.pocket_id_static_api_key.path}" \
                  "${apiUrl}" \
                  "${clientSecretsDir}" \
                  "/var/lib/prometheus-node-exporter/textfile_collectors" \
                  ${toString cfg.autoRotation.maxAgeDays} \
                  ${toString cfg.autoRotation.maxPerRun} \
                  ${lib.concatStringsSep " " (
                    lib.mapAttrsToList (
                      client: units: "${client}=${lib.concatStringsSep "," units}"
                    ) cfg.autoRotation.clientConsumers
                  )}
              '';
            };

            # Pocket ID is the SSO backbone: losing its SQLite DB loses every
            # OIDC client, user, and keypair. Nightly sqlite3 `.backup` (WAL-safe
            # online copy) to the mirrored HDD pool (3-drive repurposing, 2026-08-16).
            pocket-id-backup = {
              description = "Pocket ID SQLite backup to the HDD pool";
              after = [ "pocket-id.service" ];
              wants = [ "pocket-id.service" ];
              inherit onFailure;
              unitConfig.RequiresMountsFor = [ pocketIdBackupDir ];
              path = [ pkgs.sqlite ];
              serviceConfig = lib.mkMerge [
                (harden {
                  MemoryMax = "256M";
                  ReadWritePaths = [ pocketIdBackupDir ];
                })
                (serviceOneshotDefaults { })
                {
                  Type = "oneshot";
                  User = "pocket-id";
                  Group = "pocket-id";
                }
              ];
              script = ''
                set -euo pipefail
                stamp="$(date +%Y%m%d-%H%M%S)"
                sqlite3 "${dataDir}/data/pocket-id.db" ".backup '${pocketIdBackupDir}/pocket-id-$stamp.db'"
                find ${pocketIdBackupDir} -name "pocket-id-*.db" -mtime +14 -delete
                echo "pocket-id-backup: wrote pocket-id-$stamp.db"
              '';
            };
          };

          timers.pocket-id-secret-rotation = {
            description = "Check OIDC client secret rotation freshness";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "10m";
              OnUnitActiveSec = "1h";
            };
          };

          timers.pocket-id-auto-rotation = lib.mkIf cfg.autoRotation.enable {
            description = "Daily Pocket ID OIDC client secret auto-rotation";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              # After pocket-id-backup (04:00). OnBootSec gives a first run
              # soon after boot/deploy so the Gatus auto-rotation check
              # never sits red on a never-run unit.
              OnBootSec = "15m";
              OnCalendar = "*-*-* 05:00:00";
              Persistent = true;
              RandomizedDelaySec = "15m";
            };
          };

          timers.pocket-id-backup = {
            description = "Daily Pocket ID SQLite backup to the HDD pool";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = "*-*-* 04:00:00";
              Persistent = true;
              RandomizedDelaySec = "15m";
            };
          };
        };

        # Service-integration registry entry: the two Pocket ID
        # self-watch checks (secret-rotation freshness + SQLite BUSY
        # storms) and system-health monitoring of the pocket-id unit.
        # Pocket ID is the ONLY login path for the SSO-only surface
        # (paperless since 2026-09-02 has no second login) plus every
        # other Layer-1 app — its SQLite locking up under memory/IO
        # pressure is a homelab-wide auth SPOF event. 2026-08-22: a
        # fatal locked chain crashed the health check and lost a
        # client row; 2026-09-02: 30 "database is locked" events/24h
        # while logins still worked (degraded, not dead). Anchored
        # patterns (real \n): scan failure = scrape_errors 1 = the
        # other two conditions fail-closed red. Replaces rows in
        # gatus-config.nix.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          pocket-id = {
            inherit (cfg) enable;
            # Registered 2026-10-25 (§g.3 owner answer: the absence was an
            # oversight, not circularity avoidance — the entry carries no oidc
            # key, so the OIDC fan-out can never provision a client for
            # pocket-id itself). vHost.layer "none": the auth vHost stays
            # hand-written in caddy.nix (oauth2-proxy + pocket-id split).
            subdomain = "auth";
            homepage = {
              name = "Pocket ID";
              group = "Infrastructure";
              description = "Passkey OIDC Provider";
              icon = "pocket-id.png";
            };
            vHost.layer = "none";
            monitored = true;
            checks = [
              {
                name = "Secret Rotation Health";
                group = "Infrastructure";
                url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                interval = "1h";
                client.timeout = "10s";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] != pat(*secret_rotation_all_fresh 0\n*)"
                  "[BODY] == pat(*\nsecret_rotation_all_fresh *)"
                ];
                alert = "One or more OIDC client secrets are stale (>90d) — auto-rotation drains these (dry-run only reports; flip services.pocket-id-config.autoRotation.mode to apply)";
              }
              {
                name = "Pocket ID SQLite Health";
                group = "Infrastructure";
                url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                interval = "5m";
                client.timeout = "10s";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*\nsystem_pocket_id_busy_scrape_errors 0\n*)"
                  "[BODY] == pat(*\nsystem_pocket_id_busy_over_threshold 0\n*)"
                ];
                alert = "Pocket ID SQLite is locking up (SQLITE_BUSY storm or collector scan failed) — paperless SSO, forgejo/gatus/immich logins and every oauth2-proxy vHost are at risk. Check: journalctl -u pocket-id --since -24h --grep 'database is locked'. Collateral of memory/IO pressure (zram-full evenings); resolves when pressure drains.";
              }
            ]
            ++ lib.optionals cfg.autoRotation.enable [
              {
                name = "Pocket ID Secret Auto-Rotation";
                group = "Infrastructure";
                url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                interval = "30m";
                client.timeout = "10s";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*\nsecret_rotation_auto_run_failed 0\n*)"
                  "[BODY] == pat(*\nsecret_rotation_auto_rotated_total *)"
                ];
                alert = "Pocket ID OIDC auto-rotation failed or never ran — stale client secrets are NOT self-healing. Check: journalctl -u pocket-id-auto-rotation";
              }
            ];
            backup = {
              # Daily sqlite3 .backup of the SSO backbone (04:00 + randomized delay).
              directory = "/mnt/pool/backups/pocket-id";
              maxAgeHours = 25;
            };
          };
        };
      };
    };
}
