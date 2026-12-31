# Runbook: docs/services/grimmory.md
# Grimmory: self-hosted ebook, comic and audiobook library (github:
# grimmory-tools/grimmory, AGPL-3.0). One JVM serves the Spring Boot
# backend and the Angular frontend; she reads DRM-free books on her iPad
# in the browser reader or downloads an EPUB into Apple Books, on the home
# LAN, also while the ISP link is down.
#
# THIN LAYER over the nixpkgs module services.grimmory (the storbi.nix
# shape): nixpkgs owns the options (including `enable`, never redeclared
# here), the unit, the system user `grimmory`, the StateDirectory
# (/var/lib/grimmory), the MariaDB wiring (database.createLocally enables
# services.mysql and sets the app user's password from the passwordFile
# credential in a root ExecStartPre), the password credential
# (LoadCredential: the value never appears in the unit text) and the
# portable hardening (PrivateUsers, empty CapabilityBoundingSet,
# ProtectSystem=full, SystemCallFilter=@system-service). This file adds
# ONLY the host facts: the port registry, loopback binding, the pool
# directories for books and BookDrop (mount-gated leaf creators), the
# memory ceiling, the background I/O tier, alert routing (onFailure), the
# catalog entry and the registry entry (plain vHost, Gatus checks,
# dashboard tile, backup freshness, system-health monitoring).
#
# AUTH: vHost.layer = "plain" plus native Pocket ID OIDC (a public PKCE
# client registered through services.integration.grimmory.oidc). No
# oauth2-proxy: forward-auth would sign browser users in twice and break
# OPDS and native readers. Upstream's setup wizard is local-only, so
# grimmory-provision bootstraps the owner's local admin once, creates the
# library, and converges the app's OIDC settings (enabled, auto-provision,
# force-only); the sops admin password remains the /login?local=true
# break-glass. Pocket ID is at auth.home.lan (private 192.168.1.150), so
# OIDC_ALLOW_UNSAFE_HOSTS=true lets the OIDC RestTemplate reach it; the
# other outbound client keeps its SSRF filter.
#
# SECRETS: two sops keys in grimmory.yaml, declared in
# modules/nixos/services/sops.nix and gated on this service:
# grimmory_db_password (MariaDB credential, LoadCredential) and
# grimmory_admin_password (initial local admin / break-glass, read only by
# grimmory-provision via LoadCredential; never in the unit's environment).
# When storbi is also enabled, a third key (storbi_grimmory_password in
# platforms/nixos/secrets/storbi.yaml) feeds the dedicated `storbi` account
# that the same provisioner creates/converges as `storbi-password`.
#
# BACKUP: the nightly MariaDB dump is implemented here (plan T06):
# grimmory-backup-dir creates the pool leaf, grimmory-backup (root oneshot)
# dumps via mariadb-dump over the local unix socket — MariaDB's root@localhost
# authenticates by socket peer, so no DB password appears in the unit text —
# gzip + atomic rename, 14-day retention, timer 03:30 with OnBootSec 10min
# pinned by an eval assertion. Every command of the dump script is a store
# path (the PATH of a system unit holds coreutils, findutils, grep, sed and
# systemd alone; a bare gzip failed the first live run on 2026-12-29),
# pinned by an eval assertion too. The offsite Borg paths and the
# scripts/deploy.sh entry for -backup-dir are separate changes.
{ ... }:
{
  flake.nixosModules.grimmory =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.grimmory;
      inherit (import ../../../lib/default.nix lib)
        harden
        mkPoolDirUnit
        serviceDefaults
        serviceOneshotDefaults
        onFailure
        ioTier
        ports
        ;
      domain = config.networking.domain;

      poolRoot = "/mnt/pool/services/grimmory";
      booksDir = "${poolRoot}/books";
      bookdropDir = "${poolRoot}/bookdrop";
      backupDir = "/mnt/pool/backups/grimmory";

      # Audiblesync's decrypted archive (services.audiblesync.libraryDir,
      # 72 m4b files): read directly as Grimmory's AUDIOBOOK-only library,
      # never copied. The directory is owned audible-sync and world-readable,
      # so Grimmory can only read it.
      audibleBooksDir = "/mnt/pool/services/audible/books";
      audibleLibraryName = "Audible Library";

      healthPath = "/api/v1/healthcheck";

      # The nightly dump as text. Every command is a store path: the PATH of
      # a system unit holds coreutils, findutils, grep, sed and systemd
      # alone, so a bare tool outside that set is a 127 at run time, after
      # systemd has started the unit (the first live run, 2026-12-29 18:02:
      # `gzip: command not found`, no dump, and "Backup Freshness: grimmory"
      # paged from 18:17 to 18:47). The assertion below reads this text
      # before it is written to the store.
      backupScriptText = ''
        set -euo pipefail
        # Atomic temp-then-mv: a killed run can never leave a torn
        # file at the freshness-checked name. mktemp, not a fixed
        # $dst.tmp: the textfile-tmp audit forbids fixed tmp names
        # in shared dirs (a foreign-owned leftover at that exact
        # name would EACCES every later run; textfile-tmp FAIL,
        # fixed by the CI-triage session completing this wave).
        dst="${backupDir}/grimmory-$(${pkgs.coreutils}/bin/date +%Y-%m-%d).sql.gz"
        tmp=$(${pkgs.coreutils}/bin/mktemp "${backupDir}/.grimmory-dump.XXXXXX")
        trap '${pkgs.coreutils}/bin/unlink "$tmp" 2>/dev/null || true' EXIT
        ${config.services.mysql.package}/bin/mariadb-dump \
          --single-transaction --routines --events --databases grimmory \
          | ${pkgs.gzip}/bin/gzip -c > "$tmp"
        ${pkgs.coreutils}/bin/chmod 0644 "$tmp"
        ${pkgs.coreutils}/bin/mv -f "$tmp" "$dst"
        trap - EXIT
        # 14-day retention (miniflux/cv-backup pattern): full dump
        # each night.
        ${pkgs.findutils}/bin/find ${backupDir} -name 'grimmory-*.sql.gz' -mtime +14 -delete
        echo "grimmory-backup: wrote $dst"
      '';
      backupScript = pkgs.writeShellScript "grimmory-backup" backupScriptText;

      # The commands a shell text names BARE, i.e. resolves through the PATH
      # of its unit at run time. A word is read in command position when it
      # is the first word of a line that continues no earlier one, or the
      # word after |, ||, &&, ;, ( or a builtin that prefixes a command
      # (exec, env, ...); a first word shaped NAME= is an assignment.
      # Comment lines are skipped. A quoted string is read as well, so a
      # command after an operator inside a trap string is seen; the first
      # word of a quoted string is not (it reads as the value). A comment
      # at the end of a line is not stripped.
      shellKeywords = [
        ":"
        "true"
        "false"
        "echo"
        "printf"
        "read"
        "set"
        "trap"
        "shift"
        "unset"
        "export"
        "readonly"
        "local"
        "return"
        "exit"
        "cd"
        "pwd"
        "test"
        "wait"
        "eval"
        "type"
        "hash"
        "umask"
        "getopts"
        "let"
        "break"
        "continue"
        "declare"
        "typeset"
        "shopt"
        "call"
        "alias"
        "unalias"
        "if"
        "then"
        "elif"
        "else"
        "fi"
        "for"
        "while"
        "until"
        "do"
        "done"
        "case"
        "esac"
        "in"
        "function"
        "select"
      ];
      commandPrefixes = [
        "exec"
        "command"
        "builtin"
        "env"
        "nohup"
        "time"
      ];
      # Words keep their quotes (a quoted value is one word with its NAME=),
      # and the quotes are dropped before a word is judged.
      unquote =
        word: lib.removeSuffix "'" (lib.removeSuffix "\"" (lib.head (builtins.match "[\"']*(.*)" word)));
      bareCommandsInLine =
        continues: line:
        let
          walk =
            acc: expect: parts:
            if parts == [ ] then
              acc
            else
              let
                part = lib.head parts;
                rest = lib.drop 1 parts;
              in
              if builtins.isString part then
                walk acc (expect || builtins.match ".*(&&|[|;(]).*" part != null) rest
              else
                let
                  word = unquote (lib.head part);
                  assignment = builtins.match "[A-Za-z_][A-Za-z0-9_]*=.*" word != null;
                  bare =
                    expect
                    && !assignment
                    && !(lib.hasPrefix "/nix/store/" word)
                    && !(lib.elem word (shellKeywords ++ commandPrefixes));
                  # The value of an assignment is read as commands only where
                  # a $( opens one, which the next separator says; a command
                  # after an assignment (`env A=b tool`) is not seen.
                  expectNext = lib.elem word commandPrefixes;
                in
                walk (acc ++ lib.optional bare word) expectNext rest;
        in
        if lib.hasPrefix "#" (lib.trim line) then
          [ ]
        else
          walk [ ] (!continues) (builtins.split "([-A-Za-z0-9_./+%:,=\"']+)" line);
      bareCommands =
        text:
        let
          lines = lib.filter (line: lib.trim line != "") (lib.splitString "\n" text);
          continues = index: index > 0 && lib.hasSuffix "\\" (lib.trim (lib.elemAt lines (index - 1)));
        in
        lib.concatLists (
          lib.genList (index: bareCommandsInLine (continues index) (lib.elemAt lines index)) (
            builtins.length lines
          )
        );

      # Upstream has no OIDC env configuration: everything lives in
      # app_settings, writable only by an authenticated admin, and the
      # setup wizard creates only a LOCAL admin. grimmory-provision closes
      # both gaps: it creates the owner's local admin (username matches the
      # Pocket ID user so the first OIDC login links to this admin account),
      # creates the read-only library, then configures OIDC via the admin
      # API and turns on force-only mode. The admin password lives in sops
      # as the /login?local=true break-glass.
      adminUsername = "lars";
      adminEmail = "lars@larsartmann.cloud";
      adminName = "Lars Artmann";
      libraryName = "Kanyu Library";

      # Storbi's dedicated local library account. Grimmory's OIDC force-only
      # mode rejects local login for every non-admin account (AuthenticationService
      # .loginUser), so the account carries the admin flag and every other
      # permission stays false: it is loopback-only input for storbi's physical-
      # book import and never a browser login. When storbi is disabled the
      # account, secret and LoadCredential are left out.
      storbiOn = (config.services.storbi.enable or false);
      storbiUsername = "storbi";
      storbiName = "Storbi inventory service";
      storbiEmail = "storbi@larsartmann.cloud";

      # Java does not read the NixOS system CA bundle: its bundled truststore
      # has only public roots, so OIDC discovery/JWKS against auth.<domain>
      # (dnsblockd-CA-signed) fails PKIX. Build a private truststore at start
      # from the JRE's cacerts plus the sops dnsblockd CA and point the JVM at
      # it through JAVA_TOOL_OPTIONS. ExecStartPre runs as root for the secret;
      # the resulting keystore holds public certs only.
      jre = pkgs.temurin-jre-bin;
      truststoreDir = "/var/lib/grimmory/truststore";
      truststoreFile = "${truststoreDir}/cacerts";
      truststoreScript = pkgs.writeShellScript "grimmory-oidc-truststore" ''
        set -euo pipefail
        jre=${jre}
        dir=${truststoreDir}
        dst=${truststoreFile}
        ca="''${CREDENTIALS_DIRECTORY}/dnsblockd-ca"
        ${pkgs.coreutils}/bin/mkdir -p "$dir"
        ${pkgs.coreutils}/bin/chmod 0750 "$dir"
        tmp="$(${pkgs.coreutils}/bin/mktemp "$dir/.cacerts.XXXXXX")"
        trap '${pkgs.coreutils}/bin/unlink "$tmp" 2>/dev/null || true' EXIT
        ${pkgs.coreutils}/bin/cp "$jre/lib/security/cacerts" "$tmp"
        ${pkgs.coreutils}/bin/chmod 0644 "$tmp"
        "$jre/bin/keytool" -importcert -noprompt -trustcacerts \
          -alias dnsblockd-ca -file "$ca" -keystore "$tmp" -storepass changeit >/dev/null
        ${pkgs.coreutils}/bin/mv -f "$tmp" "$dst"
        trap - EXIT
      '';

      provisionScript = pkgs.writeShellApplication {
        name = "grimmory-provision";
        runtimeInputs = [
          pkgs.curl
          pkgs.coreutils
          pkgs.jq
        ];
        text = ''
          set -euo pipefail
          api="http://127.0.0.1:8130"
          admin_user=${lib.escapeShellArg adminUsername}
          admin_email=${lib.escapeShellArg adminEmail}
          admin_name=${lib.escapeShellArg adminName}
          library_name=${lib.escapeShellArg libraryName}
          library_path=${lib.escapeShellArg booksDir}
          audio_library_name=${lib.escapeShellArg audibleLibraryName}
          audio_library_path=${lib.escapeShellArg audibleBooksDir}
          issuer_uri=${lib.escapeShellArg "https://auth.${domain}"}
          storbi_user=${lib.escapeShellArg storbiUsername}
          storbi_name=${lib.escapeShellArg storbiName}
          storbi_email=${lib.escapeShellArg storbiEmail}
          manage_storbi=${if storbiOn then "1" else "0"}
          admin_password="$(cat "''${CREDENTIALS_DIRECTORY}/admin-password")"

          # A fresh JVM migrates the schema before the health endpoint can
          # answer; wait up to five minutes.
          ready=0
          for _ in $(seq 1 60); do
            if curl -fsS --max-time 5 "$api/api/v1/healthcheck" >/dev/null 2>&1; then
              ready=1
              break
            fi
            sleep 5
          done
          if [ "$ready" -ne 1 ]; then
            echo "grimmory-provision: healthcheck did not answer after 5 minutes" >&2
            exit 1
          fi

          setup_pending="$(curl -fsS --max-time 5 "$api/api/v1/setup/status" | jq -r '.data')"
          if [ "$setup_pending" != "true" ]; then
            setup_payload="$(jq -n --arg u "$admin_user" --arg e "$admin_email" --arg n "$admin_name" --arg p "$admin_password" '{username:$u,email:$e,name:$n,password:$p}')"
            curl -fsS --max-time 15 -X POST "$api/api/v1/setup"               -H 'Content-Type: application/json' --data "$setup_payload" >/dev/null
            echo "grimmory-provision: initial admin created ($admin_user)"
          fi

          login_payload="$(jq -n --arg u "$admin_user" --arg p "$admin_password" '{username:$u,password:$p}')"
          login_response="$(curl -fsS --max-time 15 -X POST "$api/api/v1/auth/login" -H 'Content-Type: application/json' --data "$login_payload")"
          token="$(jq -r '.accessToken // empty' <<<"$login_response")"
          if [ -z "$token" ]; then
            echo "grimmory-provision: admin login failed (grimmory_admin_password must match the local admin)" >&2
            exit 1
          fi
          auth_header="Authorization: Bearer $token"

          libraries="$(curl -fsS --max-time 15 -H "$auth_header" "$api/api/v1/libraries")"
          library_id="$(jq -r --arg name "$library_name" '[.[] | select(.name == $name) | .id][0] // empty' <<<"$libraries")"
          if [ -z "$library_id" ]; then
            library_payload="$(jq -n --arg name "$library_name" --arg path "$library_path" '{name:$name,paths:[{path:$path}],watch:true,formatPriority:["EPUB","PDF","CBX","FB2","MOBI","AZW3","AUDIOBOOK"],allowedFormats:["EPUB","PDF","CBX","FB2","MOBI","AZW3","AUDIOBOOK"]}')"
            library_response="$(curl -fsS --max-time 15 -X POST "$api/api/v1/libraries" -H "$auth_header" -H 'Content-Type: application/json' --data "$library_payload")"
            library_id="$(jq -r '.id // empty' <<<"$library_response")"
            echo "grimmory-provision: created library $library_name (id $library_id)"
          fi
          if [ -z "$library_id" ]; then
            echo "grimmory-provision: could not resolve or create library $library_name" >&2
            exit 1
          fi

          audio_library_id="$(jq -r --arg name "$audio_library_name" '[.[] | select(.name == $name) | .id][0] // empty' <<<"$libraries")"
          if [ -z "$audio_library_id" ]; then
            audio_library_payload="$(jq -n --arg name "$audio_library_name" --arg path "$audio_library_path" '{name:$name,paths:[{path:$path}],watch:true,formatPriority:["AUDIOBOOK"],allowedFormats:["AUDIOBOOK"],metadataSource:"EMBEDDED",organizationMode:"BOOK_PER_FILE"}')"
            audio_library_response="$(curl -fsS --max-time 30 -X POST "$api/api/v1/libraries" -H "$auth_header" -H 'Content-Type: application/json' --data "$audio_library_payload")"
            audio_library_id="$(jq -r '.id // empty' <<<"$audio_library_response")"
            echo "grimmory-provision: created library $audio_library_name (id $audio_library_id)"
          fi
          if [ -z "$audio_library_id" ]; then
            echo "grimmory-provision: could not resolve or create library $audio_library_name" >&2
            exit 1
          fi

          me_response="$(curl -fsS --max-time 15 -H "$auth_header" "$api/api/v1/users/me")"
          admin_id="$(jq -r '.id // empty' <<<"$me_response")"
          if [ -z "$admin_id" ]; then
            echo "grimmory-provision: could not read admin user id" >&2
            exit 1
          fi
          admin_profile_name="$(jq -r '.name // ""' <<<"$me_response")"
          admin_profile_email="$(jq -r '.email // ""' <<<"$me_response")"
          assigned_libraries="$(jq -c --argjson primary "$library_id" --argjson audio "$audio_library_id" '([.assignedLibraries[]? | .id] + [$primary, $audio]) | unique' <<<"$me_response")"
          user_update_payload="$(jq -n --arg name "$admin_profile_name" --arg email "$admin_profile_email" --argjson libraries "$assigned_libraries" '{name:$name,email:$email,assignedLibraries:$libraries}')"
          curl -fsS --max-time 15 -X PUT "$api/api/v1/users/$admin_id" -H "$auth_header" -H 'Content-Type: application/json' --data "$user_update_payload" >/dev/null
          echo "grimmory-provision: mapped admin user to libraries ($library_id, $audio_library_id)"

          if [ "$manage_storbi" = "1" ]; then
            storbi_password="$(cat "''${CREDENTIALS_DIRECTORY}/storbi-password")"
            users="$(curl -fsS --max-time 15 -H "$auth_header" "$api/api/v1/users")"
            storbi_id="$(jq -r --arg u "$storbi_user" '[.[] | select(.username == $u) | .id][0] // empty' <<<"$users")"
            if [ -z "$storbi_id" ]; then
              storbi_create="$(jq -n --arg u "$storbi_user" --arg p "$storbi_password" --arg n "$storbi_name" --arg e "$storbi_email" --argjson library "$library_id" --argjson audio "$audio_library_id" '{username:$u,password:$p,name:$n,email:$e,permissionAdmin:true,selectedLibraries:[$library,$audio]}')"
              curl -fsS --max-time 15 -X POST "$api/api/v1/auth/register" -H "$auth_header" -H 'Content-Type: application/json' --data "$storbi_create" >/dev/null
              echo "grimmory-provision: created storbi service account ($storbi_user)"
              users="$(curl -fsS --max-time 15 -H "$auth_header" "$api/api/v1/users")"
              storbi_id="$(jq -r --arg u "$storbi_user" '[.[] | select(.username == $u) | .id][0] // empty' <<<"$users")"
            fi
            if [ -z "$storbi_id" ]; then
              echo "grimmory-provision: could not resolve the storbi service account" >&2
              exit 1
            fi
            storbi_update="$(jq -n --arg n "$storbi_name" --arg e "$storbi_email" --argjson library "$library_id" --argjson audio "$audio_library_id" '{name:$n,email:$e,permissions:{admin:true},assignedLibraries:[$library,$audio]}')"
            storbi_updated="$(curl -fsS --max-time 15 -X PUT "$api/api/v1/users/$storbi_id" -H "$auth_header" -H 'Content-Type: application/json' --data "$storbi_update")"
            if [ "$(jq -r '.permissions.admin // false' <<<"$storbi_updated")" != "true" ]; then
              echo "grimmory-provision: storbi service account did not keep the admin permission (OIDC force-only blocks non-admin local logins)" >&2
              exit 1
            fi
            storbi_login="$(jq -n --arg u "$storbi_user" --arg p "$storbi_password" '{username:$u,password:$p}')"
            if ! curl -fsS --max-time 15 -X POST "$api/api/v1/auth/login" -H 'Content-Type: application/json' --data "$storbi_login" >/dev/null 2>&1; then
              storbi_password_update="$(jq -n --argjson id "$storbi_id" --arg p "$storbi_password" '{userId:$id,newPassword:$p}')"
              curl -fsS --max-time 15 -X PUT "$api/api/v1/users/change-user-password" -H "$auth_header" -H 'Content-Type: application/json' --data "$storbi_password_update" >/dev/null
              if ! curl -fsS --max-time 15 -X POST "$api/api/v1/auth/login" -H 'Content-Type: application/json' --data "$storbi_login" >/dev/null 2>&1; then
                echo "grimmory-provision: storbi service account still cannot log in after the password reset" >&2
                exit 1
              fi
              echo "grimmory-provision: reset the storbi service account password from sops"
            fi
            echo "grimmory-provision: converged storbi service account ($storbi_user, libraries $library_id $audio_library_id)"
          fi

          provider_payload="$(jq -n --arg issuer "$issuer_uri" '{providerName:"Pocket ID",clientId:"grimmory",issuerUri:$issuer,scopes:"openid profile email groups offline_access",claimMapping:{username:"preferred_username",email:"email",name:"name",groups:"groups"}}')"
          auto_payload="$(jq -n --argjson library "$library_id" --argjson audio "$audio_library_id" '{enableAutoProvisioning:true,allowLocalAccountLinking:true,defaultPermissions:["permissionDownload","permissionAccessOpds","permissionAccessLibraryStats","permissionAccessUserStats"],defaultLibraryIds:[$library,$audio]}')"
          settings_payload="$(jq -n             --argjson provider "$provider_payload"             --argjson auto "$auto_payload"             '[
              {name:"OIDC_PROVIDER_DETAILS",value:$provider},
              {name:"OIDC_PROVIDER_CLIENT_SECRET",value:""},
              {name:"OIDC_ENABLED",value:true},
              {name:"OIDC_AUTO_PROVISION_DETAILS",value:$auto},
              {name:"OIDC_SESSION_DURATION_HOURS",value:720},
              {name:"OIDC_FORCE_ONLY_MODE",value:true}
            ]')"
          curl -fsS --max-time 20 -X PUT "$api/api/v1/settings"             -H "$auth_header" -H 'Content-Type: application/json'             --data "$settings_payload" >/dev/null
          echo "grimmory-provision: Pocket ID OIDC converged (force-only on)"
        '';
      };

      # The two pool leaf creators declared below. Their names end in
      # `-dir`, not in a converger suffix (-dirs, -setup, -backup-dir):
      # those must be listed in scripts/deploy.sh (deploy-restart-audit).
      booksDirUnit = "grimmory-books-dir.service";
      bookdropDirUnit = "grimmory-bookdrop-dir.service";
      poolDirUnits = [
        booksDirUnit
        bookdropDirUnit
      ];
    in
    {
      # Platform-truth catalog entry (ADR-008): unconditional. The app
      # exists platform-wide even where a host has it disabled. The
      # catalog OPTION comes from nixosModules.catalog (auto-discovered
      # alongside this module; a host that imports neither fails loudly
      # at eval, the point).
      imports = [
        {
          services.catalog.grimmory = {
            subdomain = "grimmory";
            port = ports.grimmory;
            description = "Self-hosted ebook, comic and audiobook library for Kanyu";
            inherit healthPath;
          };
        }
      ];

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            # Self-pin (miniflux 2026-12-01 stale dump): read the RENDERED
            # timer, so a later edit dropping the boot-settled trigger fails
            # eval instead of silently consuming the next post-outage
            # catch-up.
            assertion = (config.systemd.timers.grimmory-backup.timerConfig.OnBootSec or null) == "10min";
            message = "grimmory-backup.timer: OnBootSec must stay 10min - without it the Persistent catch-up fires at timers.target before the DAS enumerates, and a run lost behind the pool mount's device timeout is never replayed (miniflux 2026-12-01: 26 h stale dump)";
          }
          {
            # Self-pin (2026-12-29, a bare gzip in the first live dump): every
            # command of the backup script is a store path. The unit's PATH
            # resolves none that is bare, so the run is a 127 with nothing
            # said at eval: no dump, and the freshness check paged.
            assertion = bareCommands backupScriptText == [ ];
            message = "grimmory-backup: name every command by its store path, the unit PATH resolves none of these: ${toString (bareCommands backupScriptText)}";
          }
        ];

        services.grimmory = {
          # Loopback only: Caddy proxies grimmory.<domain> to it.
          host = "127.0.0.1";
          port = ports.grimmory;
          stateDir = "/var/lib/grimmory";
          inherit booksDir bookdropDir;

          database = {
            # Local MariaDB on the loopback interface (nixpkgs: the
            # database and its user are created at start).
            createLocally = true;
            name = "grimmory";
            user = "grimmory";
            host = "127.0.0.1";
            port = ports.mysql;
            passwordFile = config.sops.secrets.grimmory_db_password.path;
          };

          # nixpkgs merges its own keys (SERVER_ADDRESS, BOOKLORE_PORT,
          # APP_PATH_CONFIG, APP_BOOKDROP_FOLDER, DATABASE_*) into this
          # attrset with mkDefault.
          environment = {
            API_DOCS_ENABLED = "false";
            # Pocket ID resolves auth.home.lan to 192.168.1.150 (private
            # range); the app's OIDC RestTemplate rejects private targets
            # unless this is on. Only the OIDC client uses the unsafe
            # request factory; other outbound calls keep the SSRF filter.
            OIDC_ALLOW_UNSAFE_HOSTS = "true";
            # Platform threads, not virtual: on JDK 25 the OIDC login burst
            # (sidebar version check + bookdrop + library calls) deadlocked
            # every Tomcat virtual thread behind Spring Boot's nested-JAR
            # UrlNestedJarFile monitor (thread dump 2026-12-30, app frozen,
            # endless dashboard skeleton). application.yaml's tomcat max 10
            # assumes virtual threads; raise it for platform threads.
            SPRING_THREADS_VIRTUAL_ENABLED = "false";
            SERVER_TOMCAT_THREADS_MAX = "200";
            # PKIX trust for the dnsblockd-CA-signed auth.<domain> issuer; the
            # keystore is rebuilt by the root ExecStartPre below. changeit is
            # the public default truststore password, not a secret.
            JAVA_TOOL_OPTIONS = "-Djavax.net.ssl.trustStore=${truststoreFile} -Djavax.net.ssl.trustStorePassword=changeit -Djavax.net.ssl.trustStoreType=PKCS12";
          }
          # The JVM reads its time zone from TZ when set (otherwise from
          # /etc/localtime); only a host that declares one gets the entry.
          // (lib.optionalAttrs (config.time.timeZone != null) {
            TZ = config.time.timeZone;
          });
        };

        # MariaDB is new on this host and arrives through this service:
        # the nixpkgs default already binds the loopback address; pinned
        # here so the exposure is stated where the database is enabled.
        services.mysql.settings.mysqld.bind-address = lib.mkIf cfg.database.createLocally "127.0.0.1";

        systemd.services = {
          grimmory = {
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            # The pool leaves must exist before systemd builds the unit's
            # mount namespace: nixpkgs lists booksDir and bookdropDir in
            # ReadWritePaths, and a missing entry aborts the start with
            # 226/NAMESPACE.
            after = poolDirUnits;
            wants = poolDirUnits;
            # A detached pool fails the start as a clean dependency error
            # instead of letting the service write onto the root fs (the
            # mount-gating-audit form for those ReadWritePaths entries).
            unitConfig.RequiresMountsFor = [ "/mnt/pool" ];
            serviceConfig = lib.mkMerge [
              # 2G for ONE JVM (Spring Boot backend + embedded frontend),
              # a plan value and not a measurement: read the unit's RSS
              # after a few library sessions before changing it. The JVM
              # derives its default heap from this cgroup limit (a
              # quarter), so a larger heap needs JAVA_TOOL_OPTIONS in
              # services.grimmory.environment (extraArgs lands after
              # -jar). Passed INTO harden so MemoryHigh follows (80% of
              # 2G, not of harden's 512M default).
              (harden { MemoryMax = "2G"; })
              (serviceDefaults { })
              # Boot-gated (nixpkgs: wantedBy multi-user.target), so the
              # IO tier audit demands a tier: a reader serving books on
              # request.
              ioTier.background
              {
                # LoadCredential exposes the sops CA to the service user;
                # the unprivileged ExecStartPre builds the JRE truststore.
                LoadCredential = lib.mkAfter [ "dnsblockd-ca:${config.sops.secrets.dnsblockd_ca_cert.path}" ];
                ExecStartPre = lib.mkAfter [ "${truststoreScript}" ];
              }
            ];
          };

          # Pool leaf creators: the ONLY sanctioned creators of a
          # directory under the removable /mnt/pool mount (mkPoolDirUnit
          # invariants; never a tmpfiles rule, which would land on the
          # root fs before the mount and shadow the pool copy). Owned by
          # the service user: Grimmory writes into both.
          grimmory-books-dir = lib.mkMerge [
            (mkPoolDirUnit {
              description = "Create the Grimmory books directory on the HDD pool";
              directory = booksDir;
              owner = cfg.user;
              group = cfg.group;
              mode = "0750";
            })
            # mkPoolDirUnit bakes no IO tier; the boot-transaction audit
            # requires one on every multi-user-wanted unit.
            { serviceConfig = ioTier.background; }
          ];

          grimmory-bookdrop-dir = lib.mkMerge [
            (mkPoolDirUnit {
              description = "Create the Grimmory BookDrop directory on the HDD pool";
              directory = bookdropDir;
              owner = cfg.user;
              group = cfg.group;
              mode = "0750";
            })
            { serviceConfig = ioTier.background; }
          ];

          # The nixpkgs MariaDB unit this service enables carries no IO
          # tier, and the boot-transaction audit (io-tier-coverage-audit)
          # requires one on every multi-user-wanted unit. A database reads
          # and writes continuously, so it gets the database tier, not the
          # metadata-only exemption.
          mysql = lib.mkIf cfg.database.createLocally { serviceConfig = ioTier.heavyDB; };

          # Nightly backup of the Grimmory MariaDB database (the app keeps no
          # other durable state besides the pool leaves). Root runs mariadb-dump
          # over the local unix socket — MariaDB's root@localhost authenticates
          # by socket peer, so no DB password appears in the unit text or the
          # store (miniflux pg_dump peer-auth pattern). The dump binary lives in
          # config.services.mysql.package (MariaDB ≥ 10.4 ships bin/
          # mariadb-dump), never the ambient PATH.
          grimmory-backup-dir = lib.mkMerge [
            (mkPoolDirUnit {
              description = "Create Grimmory backup directory on the HDD pool";
              directory = backupDir;
              # Owner omitted → root-owned 0755 (default mode): the dump runs
              # as root and needs no service-user write access to the leaf.
            })
            # mkPoolDirUnit bakes no IO tier; the io-tier-coverage-audit
            # requires one on every multi-user-wanted unit.
            { serviceConfig = ioTier.background; }
          ];

          grimmory-backup = {
            description = "Grimmory MariaDB backup (mariadb-dump gzip)";
            after = [
              "mysql.service"
              "grimmory.service"
              "grimmory-backup-dir.service"
            ];
            wants = [
              "grimmory-backup-dir.service"
              "mysql.service"
            ];
            # Order AFTER the pool mount: a detached DAS fails the run as a
            # clean dependency error instead of 226/NAMESPACE (btrbk doctrine).
            unitConfig.RequiresMountsFor = [ backupDir ];
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                ExecStart = backupScript;
                ReadWritePaths = [ backupDir ];
              }
              (serviceOneshotDefaults { })
              ioTier.background
            ];
          };

          # Upstream only accepts OIDC settings from an authenticated admin,
          # and needs a local admin before OIDC can bootstrap. Timer-triggered
          # at boot (see below) and explicitly started by scripts/deploy.sh,
          # so it never holds the boot transaction behind the JVM start.
          grimmory-provision = {
            description = "Bootstrap Grimmory admin/library/Storbi account and converge Pocket ID OIDC";
            after = [
              "grimmory.service"
              "pocket-id.service"
            ];
            wants = [
              "grimmory.service"
              "pocket-id.service"
            ];
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                RemainAfterExit = true;
                ExecStart = lib.getExe provisionScript;
                LoadCredential = [
                  "admin-password:${config.sops.secrets.grimmory_admin_password.path}"
                ]
                ++ lib.optionals storbiOn [
                  "storbi-password:${config.sops.secrets.storbi_grimmory_password.path}"
                ];
                TimeoutStartSec = "10min";
              }
              # The script only talks to the loopback API; no pool writes.
              (harden { MemoryMax = "256M"; })
              (serviceOneshotDefaults { })
              ioTier.background
            ];
          };
        };

        systemd.timers.grimmory-provision = {
          description = "Converge Grimmory Pocket ID OIDC after boot";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "2min";
            AccuracySec = "1min";
          };
        };

        systemd.timers.grimmory-backup = {
          description = "Nightly Grimmory MariaDB backup";
          wantedBy = [ "timers.target" ];
          after = [ "mnt-pool.mount" ];
          timerConfig = {
            # 03:30 — staggered after the ~02:45 miniflux pg_dump window.
            OnCalendar = "*-*-* 03:30:00";
            RandomizedDelaySec = "10min";
            Persistent = true;
            # Without it the Persistent catch-up fires at timers.target before
            # the DAS enumerates (miniflux 2026-12-01); pinned by the
            # assertion at the top of this config block.
            OnBootSec = "10min";
          };
        };

        # Service-integration registry entry: fans out to the Caddy vHost
        # (plain: native OIDC, so no double-auth layer), the Gatus checks,
        # the dashboard tile, the backup freshness check, system-health and
        # the Pocket ID OIDC client.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          grimmory = {
            enable = true;
            subdomain = "grimmory";
            inherit (cfg) port;
            vHost.layer = "plain";
            # Pocket ID docs require a public PKCE client (no secret). The
            # browser auth redirect must origin-match the app and end in
            # /oauth2-callback; launchURL is the Pocket ID UI shortcut.
            oidc = {
              name = "Grimmory";
              clientId = "grimmory";
              launchURL = "https://grimmory.${domain}";
              callbackURLs = [ "https://grimmory.${domain}/oauth2-callback" ];
              pkceEnabled = true;
              isPublic = true;
              logoFile = ../../../assets/grimmory.svg;
            };
            checks = [
              {
                name = "Grimmory";
                group = "Media";
                path = healthPath;
                interval = "30s";
                conditions = [
                  "[STATUS] == 200"
                  "[RESPONSE_TIME] < 1000"
                  # The app's own liveness (upstream HealthcheckController:
                  # data.status = "UP", message "Pong", compact JSON). It
                  # does not query MariaDB: a dead database shows as a
                  # broken library in the UI, not as a red check.
                  "[BODY] == pat(*\"status\":\"UP\"*)"
                ];
                alert = "Grimmory does not answer its health probe on the loopback port: grimmory.service is down, crash-looping or still starting. Check: systemctl status grimmory, journalctl -u grimmory -n 50 (a failed start names its cause there: the sops DB password file is missing or empty, MariaDB is unreachable, the pool directories were not created). Runbook: docs/services/grimmory.md";
              }
              {
                name = "Grimmory vHost";
                group = "Media";
                url = "https://grimmory.${domain}${healthPath}";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[RESPONSE_TIME] < 2000"
                  "[BODY] == pat(*\"status\":\"UP\"*)"
                ];
                alert = "Grimmory vHost failed: grimmory.${domain} did not answer 200 with the health body within 2 s. The loopback check (Grimmory) tells whether the app or the serving chain is at fault: Caddy, the dnsblockd-CA certificate, or the DNS name. Runbook: docs/services/grimmory.md";
              }
            ];
            homepage = {
              name = "Grimmory";
              group = "Media";
              description = "Ebook library (Kanyu)";
              # The upstream brand mark (assets/grimmory.svg): the pinned
              # dashboard-icons pack has no Grimmory glyph.
              icon = "grimmory.svg";
              iconFile = ../../../assets/grimmory.svg;
            };
            backup = {
              # The nightly MariaDB dump (grimmory-backup.timer).
              directory = backupDir;
              filePattern = "grimmory-*.sql.gz";
              maxAgeHours = 25;
            };
            monitored = true;
          };
        };
      };
    };
}
