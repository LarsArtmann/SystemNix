# Runbook: docs/services/opencloud.md
# OpenCloud — self-hosted file sync & share platform (opencloud-eu/opencloud).
# Wraps the nixpkgs module (services.opencloud) with SystemNix wiring:
#   - Production line (opencloud-production 7.2.4, no-downgrade-across-lines)
#   - External OIDC via Pocket ID (Layer 1, plain reverse_proxy): ALL OpenCloud
#     clients (web/desktop/android) are PUBLIC PKCE clients with PREDEFINED
#     client IDs, discovered by the clients through OpenCloud's webfinger
#     service (ADR-0003). Pocket ID supports isPublic + pkceEnabled clients
#     and pins custom client IDs (provision createAttrs id), and its
#     callback_url_util implements the OIDC loopback-port exemption for the
#     desktop client's http://127.0.0.1:<random-port> redirect.
#   - Role bootstrap WITHOUT the two-deploy dance: PROXY_ROLE_ASSIGNMENT_DRIVER
#     = oidc + the UPSTREAM DEFAULT role mapping (claim values opencloudAdmin/
#     opencloudUser) + Pocket ID userGroups with exactly those names. Every
#     login maps groups -> roles declaratively; unmapped users fail CLOSED
#     (LAN-only pilot: only provisioned group members can log in at all).
#     Fallback if desktop login ever breaks on the oidc driver (the historical
#     opencloud-eu/desktop#217 class, closed 2026-09-02): flip
#     PROXY_ROLE_ASSIGNMENT_DRIVER to "default" + GRAPH_ASSIGN_DEFAULT_USER_ROLE
#     to "true" in ONE deploy — roles already assigned to users persist.
#   - stateDir is a POOL SUBVOLUME (Set-B storage, btrbk-pool snapshots the
#     services/* roster): created by the mount-gated opencloud-storage-dir
#     oneshot (tq-storage-dir pattern), NOT by tmpfiles (shadow-dir class).
#     The nixpkgs module's tmpfiles rules for stateDir/idm are neutralized for
#     the same reason; the oneshot owns both directories.
#   - Embedded IdP is EXCLUDED (OC_EXCLUDE_RUN_SERVICES=idp) but the embedded
#     IDM (LDAP) stays: auto-provisioning (PROXY_AUTOPROVISION_ACCOUNTS=true)
#     writes first-login users into it. `opencloud init` (the module's
#     opencloud-init-config oneshot) MUST run once to generate + persist the
#     IDM/service secrets into /etc/opencloud/opencloud.yaml — the service
#     itself cannot write there (read-only store config), so skipping init
#     would re-generate random secrets on every restart and corrupt the IDM.
#     ADMIN_PASSWORD feeds that init; it is a random sops value nobody ever
#     needs (the embedded admin cannot log in anywhere with the idp excluded).
#   - posix storage driver (default): metadata in xattrs, no database — fits
#     the plain-files BTRFS doctrine. rsync of the state tree needs -X.
_: {
  flake.nixosModules.opencloud =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.opencloud;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        serviceOneshotDefaults
        onFailure
        ioTier
        ports
        ;
      domain = config.networking.domain;
      stateDir = "/mnt/pool/services/opencloud";
      provisionEnabled = config.services.pocket-id-config.provision.enable or false;
      issuer = "https://auth.${domain}";
      ocUrl = "https://cloud.${domain}";
    in
    {
      # Platform-truth catalog entry (ADR-008): unconditional — the service
      # exists platform-wide even where this host has it disabled. Missing
      # import of the catalog module fails loudly at eval (the point).
      imports = [
        {
          services.catalog.opencloud = {
            subdomain = "cloud";
            port = ports.opencloud;
            description = "OpenCloud file sync and share (Pocket ID SSO)";
            healthPath = "/";
          };
        }
      ];

      config = lib.mkIf cfg.enable {
        # ── eval-time guard: the ocis 7.2.4 port-behavior truth (pinned) ──
        # Deploy #8 re-derived this from scratch after the nixpkgs module's
        # `port` option implied configurability it does not have:
        #   • PROXY_HTTP_ADDR IS honored — the proxy bind follows the
        #     configured port exactly (10-27 "ignores env" was a misread of
        #     the standalone `web` service's listener).
        #   • `web` binds its ocis-COMPILED-IN loopback 9100 regardless of
        #     env — NOT configurable in 7.2.4.
        #   • NATS_PORT is a NO-OP — embedded NATS stays on compiled-in 9233.
        # The 9500 move exists precisely to keep proxy and web apart
        # (deploy-time EADDRINUSE race class, 2026-11-02 strace +
        # /proc/net/tcp proof — lib/ports.nix opencloud/opencloud-nats).
        assertions = [
          {
            assertion = cfg.port == 9500;
            message = "services.opencloud.port must stay 9500: outside the ocis-compiled 9100-9304 internal band so the proxy (env-honored) cannot race the `web` service's compiled-in 9100 bind (EADDRINUSE → CSP-reload panic cascade, deploy #8, 2026-11-02).";
          }
          {
            assertion = !(cfg.environment ? "NATS_PORT");
            message = "services.opencloud.environment.NATS_PORT is a NO-OP in ocis 7.2.4 (embedded NATS binds compiled-in 9233); setting it implies configurability that does not exist.";
          }
          {
            assertion = !(cfg.environment ? "PROXY_HTTP_ADDR");
            message = "do not set services.opencloud.environment.PROXY_HTTP_ADDR: the module's `port` option already drives the proxy bind (env-honored) — a second source of truth re-creates the port-split trap.";
          }
          {
            assertion = cfg.environment ? "PROXY_TLS" && cfg.environment.PROXY_TLS == "false";
            message = "services.opencloud.environment.PROXY_TLS must stay \"false\": upstream default true serves self-signed TLS that Caddy's plain reverse_proxy rejects (HTTP-request-to-HTTPS-server 400 → ERR_HTTP2_PROTOCOL_ERROR, live 2026-11-02); TLS terminates at Caddy.";
          }
        ];

        services.opencloud = {
          # Production line: no downgrade support across lines — never switch
          # an initialized instance from opencloud-production to opencloud.
          package = pkgs.opencloud-production;
          address = "127.0.0.1";
          port = ports.opencloud;
          url = ocUrl;
          inherit stateDir;

          # NO `settings` on purpose: an empty settings.opencloud is the
          # opencloud-init-config oneshot's trigger condition — providing any
          # file named opencloud.yaml would skip `opencloud init` and lose the
          # persisted IDM secrets (see module header). All overrides ride the
          # environment (env vars override YAML deterministically).
          environment = {
            # ── behind Caddy: plain HTTP on the loopback listener ──
            # Upstream default PROXY_TLS=true serves self-signed TLS on the
            # proxy port; Caddy's plain reverse_proxy then gets Go's
            # "Client sent an HTTP request to an HTTPS server" 400 and the
            # browser surfaces ERR_HTTP2_PROTOCOL_ERROR (live 2026-11-02).
            # TLS terminates at Caddy; the public OC_URL stays https.
            PROXY_TLS = "false";

            # ── external IdP (Pocket ID) ──
            OC_EXCLUDE_RUN_SERVICES = "idp";
            OC_OIDC_ISSUER = issuer;
            # Upstream consumes this for IdP login-page wiring; it does NOT
            # touch the CSP — the IdP origin must be added via the CSP file
            # below (misread corrected live 2026-11-02).
            IDP_DOMAIN = "auth.${domain}";
            # ── CSP: allow the external IdP origin ──
            # Deep-merged (maps merged, slices concatenated + deduped) into
            # the proxy's built-in default CSP (source-verified v7.2.4
            # services/proxy/pkg/middleware/security.go): the SPA must fetch
            # the OIDC discovery document (connect-src) and load the
            # silent-renew iframe (frame-src) from auth.<domain> — without
            # this the sign-in dies in the browser on a CSP refusal
            # (live 2026-11-02).
            PROXY_CSP_CONFIG_FILE_LOCATION = toString (
              pkgs.writeText "opencloud-csp.yaml" ''
                directives:
                  connect-src:
                    - https://auth.${domain}
                  frame-src:
                    - https://auth.${domain}
              ''
            );
            PROXY_OIDC_ACCESS_TOKEN_VERIFY_METHOD = "jwt";
            PROXY_OIDC_REWRITE_WELLKNOWN = "true";
            PROXY_AUTOPROVISION_ACCOUNTS = "true";
            # preferred_username -> username is the proxy default mapping and
            # Pocket ID emits preferred_username; stated for the record.
            PROXY_USER_OIDC_CLAIM = "preferred_username";
            PROXY_USER_CS3_CLAIM = "username";

            # ── role assignment: declarative via Pocket ID groups ──
            # Upstream DEFAULT mapping applies (opencloudAdmin/opencloudUser/
            # opencloudSpaceAdmin/opencloudGuest) — Pocket ID userGroups below
            # carry exactly those names, so no role_mapping YAML is needed.
            PROXY_ROLE_ASSIGNMENT_DRIVER = "oidc";
            PROXY_ROLE_ASSIGNMENT_OIDC_CLAIM = "groups";
            # With the oidc driver every login maps from the claim; the
            # default-role fallback must stay off (upstream recommendation).
            GRAPH_ASSIGN_DEFAULT_USER_ROLE = "false";

            # ── webfinger client discovery (defaults made explicit) ──
            # `groups` appended on every client: the role mapping reads the
            # groups claim from the user's token — a client that does not
            # request it produces the "no roles in user claims" login failure
            # (the desktop#217 class).
            WEBFINGER_WEB_OIDC_CLIENT_ID = "web";
            WEBFINGER_WEB_OIDC_CLIENT_SCOPES = "openid profile email groups";
            WEBFINGER_DESKTOP_OIDC_CLIENT_ID = "OpenCloudDesktop";
            WEBFINGER_DESKTOP_OIDC_CLIENT_SCOPES = "openid profile email offline_access groups";
            WEBFINGER_ANDROID_OIDC_CLIENT_ID = "OpenCloudAndroid";
            WEBFINGER_ANDROID_OIDC_CLIENT_SCOPES = "openid profile email offline_access groups";

            # ── web apps (extensions): JSON Viewer + Unzip ──
            # Served read-only from a Nix store tree — the upstream docs'
            # imperative `$OC_DATA_DIR/web/assets/apps` copy is not usable
            # here. Pins and the web-7/web-8 compatibility rule live in
            # pkgs/opencloud-web-apps.nix.
            WEB_ASSET_APPS_PATH = "${pkgs.opencloud-web-apps}/apps";
          };

          # Consumed by opencloud-init-config (root oneshot) when it runs
          # `opencloud init`; inert afterwards. Random sops value — the
          # embedded admin has no login surface (idp excluded).
          environmentFile = config.sops.templates."opencloud-env".path;
        };

        # One secret only: the init-time embedded-admin password. The three
        # OIDC clients are PUBLIC (no secrets). Owner stays root — both
        # consuming units (init oneshot + opencloud.service) read the env file
        # as root/PID1 before dropping privileges.
        sops.secrets."opencloud_admin_password" = {
          sopsFile = ../../../platforms/nixos/secrets/opencloud.yaml;
          restartUnits = [ "opencloud.service" ];
        };
        sops.templates."opencloud-env" = {
          content = ''
            ADMIN_PASSWORD=${config.sops.placeholder.opencloud_admin_password}
          '';
          restartUnits = [ "opencloud.service" ];
        };

        # The nixpkgs module tmpfiles-creates stateDir (+idm) in early sysinit
        # — on a detached DAS that lands on the ROOT fs (shadow-dir class,
        # atticd doctrine). opencloud-storage-dir owns both, mount-gated.
        systemd.tmpfiles.settings."10-opencloud" = lib.mkForce { };
        users.users.opencloud.createHome = lib.mkForce false;

        systemd.services = {
          # The nixpkgs module's init oneshot (`opencloud init`, runs once per
          # host when /etc/opencloud/opencloud.yaml is absent) ships neither a
          # TimeoutStartSec nor an IO tier — both audit-gated (a wedged oneshot
          # start job defaults to an INFINITE timeout and holds the boot
          # transaction open). Convergence here, not an override of upstream.
          opencloud-init-config = {
            serviceConfig = lib.mkMerge [
              { TimeoutStartSec = "5min"; }
              ioTier.background
            ];
          };

          # Pool subvolume bootstrap (tq-storage-dir pattern): subvolume (so
          # btrbk-pool can snapshot it) + idm subdir the upstream tmpfiles
          # would have created. Idempotent; converges on every boot/deploy.
          # deploy-restart-audit: -storage-dir converger, restart per deploy
          # via the scripts/deploy.sh provisioner loop.
          opencloud-storage-dir = {
            description = "Create OpenCloud state subvolume on the HDD pool";
            wantedBy = [ "multi-user.target" ];
            before = [ "opencloud.service" ];
            unitConfig.RequiresMountsFor = [ stateDir ];
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = "root";
                RemainAfterExit = true;
              }
              (harden {
                # subvolume create needs CAP_SYS_ADMIN, chown CAP_CHOWN, the
                # re-run chmod on the already-chowned dir CAP_FOWNER (tq
                # pattern); harden{}'s empty bounding set EPERMs all without.
                CapabilityBoundingSet = "CAP_SYS_ADMIN CAP_CHOWN CAP_FOWNER CAP_DAC_OVERRIDE";
                ReadWritePaths = [ "/mnt/pool/services" ];
              })
              (serviceOneshotDefaults { })
              ioTier.background
            ];
            script = ''
              dir=${stateDir}
              if [ ! -e "$dir" ]; then
                # Subvolume (not plain dir) so btrbk-pool can snapshot it —
                # mirrors the tq/atticd pool placement. Falls back to a plain
                # dir only on non-btrfs filesystems.
                if ! ${pkgs.btrfs-progs}/bin/btrfs subvolume create "$dir"; then
                  mkdir -p "$dir"
                fi
              else
                mkdir -p "$dir"
              fi
              chown opencloud:opencloud "$dir"
              chmod 0750 "$dir"
              # idm subdir: upstream tmpfiles created it; we own it now.
              mkdir -p "$dir/idm"
              chown opencloud:opencloud "$dir/idm"
              chmod 0750 "$dir/idm"
            '';
          };

          opencloud = {
            description = lib.mkForce "OpenCloud file sync and share platform";
            after = [
              "opencloud-storage-dir.service"
            ]
            ++ lib.optionals provisionEnabled [
              "pocket-id-provision.service"
              "pocket-id.service"
            ];
            wants = [
              "opencloud-storage-dir.service"
            ]
            ++ lib.optionals provisionEnabled [
              "pocket-id-provision.service"
              "pocket-id.service"
            ];
            # A detached DAS must fail the start as a dependency error, not
            # write into a root-fs shadow (immich/atticd doctrine).
            unitConfig.RequiresMountsFor = [ stateDir ];
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            serviceConfig = lib.mkMerge [
              # MemoryMax INTO harden (MemoryHigh derives; watermark audit)
              (harden { MemoryMax = "1G"; })
              (serviceDefaults { })
              # File platform on spinning RAID1 disks: BE/6 background.
              ioTier.background
              {
                # First start runs init + IDM/LDAP bootstrap under pool IO;
                # the global 3min ceiling is tight for it.
                TimeoutStartSec = "5min";
              }
            ];
          };
        };

        # Pocket ID: the three OpenCloud public PKCE clients + the role-mapping
        # user groups. Client IDs are PREDEFINED (OpenCloud webfinger hands
        # them to the clients); callbacks byte-match the clients' redirects
        # (upstream compose keycloak configs are the source of truth).
        services.pocket-id-config.provision = lib.optionalAttrs (options ? services.pocket-id-config) {
          extraOidcClients =
            let
              # All OpenCloud clients: public (no secret) + PKCE, matching the
              # upstream "public clients using authorization code flow with
              # PKCE" contract (docs external-idp.md requirements).
              opencloudClient = name: clientId: callbacks: {
                inherit name clientId;
                callbackURLs = callbacks;
                isPublic = true;
                pkceEnabled = true;
                launchURL = ocUrl;
              };
            in
            [
              (opencloudClient "OpenCloud Web" "web" [
                "${ocUrl}/oidc-callback.html"
                "${ocUrl}/oidc-silent-redirect.html"
              ])
              (opencloudClient "OpenCloud Desktop" "OpenCloudDesktop" [
                # Loopback redirects; Pocket ID's callback matcher implements
                # the OIDC loopback port exemption (any port matches these).
                "http://127.0.0.1"
                "http://localhost"
              ])
              (opencloudClient "OpenCloud Android" "OpenCloudAndroid" [
                "oc://android.opencloud.eu"
              ])
            ];

          # Role mapping groups: names MUST equal the upstream default role
          # mapping claim values (PROXY_ROLE_ASSIGNMENT_OIDC_CLAIM=groups +
          # default role_mapping). Unmapped users fail login — fail-closed is
          # the intended LAN-only pilot posture.
          userGroups = [
            {
              name = "opencloudAdmin";
              friendlyName = "OpenCloud Admins";
              memberUsernames = [ config.users.primaryUser ];
            }
            {
              name = "opencloudUser";
              friendlyName = "OpenCloud Users";
              memberUsernames = [ config.users.primaryUser ];
            }
          ];
        };

        # Service-integration registry entry (integration.nix): ONE
        # declaration fans out to Caddy vHost (plain — native OIDC, forward-
        # auth would double-auth), Gatus checks, dashboard tile, system-health
        # monitored unit. CAVEAT (flake-check-proven 2026-09-15): the
        # options?-guard does not survive a standalone import with enable=true
        # — VM tests MUST co-import integration.nix.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          opencloud = {
            subdomain = "cloud";
            port = ports.opencloud;
            # Layer 1 native OIDC — plain reverse_proxy, NEVER protectedVHost.
            vHost.layer = "plain";
            checks = [
              {
                # Liveness: `/` redirects (302) to the sign-in/IdP flow when
                # unauthenticated — "< 400" covers both the redirect and any
                # direct 200 render; a dead proxy answers nothing.
                name = "OpenCloud";
                group = "Files";
                path = "/";
                interval = "5m";
                conditions = [
                  "[STATUS] < 400"
                  "[RESPONSE_TIME] < 2000"
                ];
                alert = "OpenCloud down — cloud.${domain} unreachable. Check: systemctl status opencloud, journalctl -u opencloud";
              }
              {
                # Functional: webfinger is the client-discovery surface every
                # OpenCloud client (web/desktop/android) hits before login —
                # it proves the OIDC wiring answers, not just the web server.
                name = "OpenCloud WebFinger Discovery";
                group = "Files";
                path = "/.well-known/webfinger?resource=${ocUrl}";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*oidc-callback*)"
                ];
                alert = "OpenCloud webfinger discovery broken — clients cannot find their OIDC client config. Check journalctl -u opencloud";
              }
            ];
            homepage = {
              name = "OpenCloud";
              group = "Files";
              description = "File sync and share (Pocket ID SSO)";
              # The dashboard-icons pack carries no OpenCloud mark, so the
              # official GitHub org avatar is vendored as a local copy (no
              # per-page-load fetch from avatars.githubusercontent.com).
              icon = "opencloud.png";
              iconFile = ../../../assets/opencloud-logo.png;
            };
            monitored = true;
            oidc = {
              # The web client rides the registry fan-out; OpenCloudDesktop/
              # OpenCloudAndroid are provisioned via extraOidcClients above
              # (this field carries a single client).
              name = "OpenCloud Web";
              clientId = "web";
              launchURL = ocUrl;
              callbackURLs = [
                "${ocUrl}/oidc-callback.html"
                "${ocUrl}/oidc-silent-redirect.html"
              ];
              isPublic = true;
              pkceEnabled = true;
            };
          };
        };
      };
    };
}
