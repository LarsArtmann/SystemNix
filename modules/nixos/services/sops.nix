# sops-nix secret definitions for all SystemNix services
_:
let
  secretsDir = ./../../../platforms/nixos/secrets;

  mkSecrets =
    file: defaults: names:
    names
    |> map (name: {
      inherit name;
      value = defaults // {
        sopsFile = secretsDir + "/${file}";
      };
    })
    |> builtins.listToAttrs;

  mkKeyedSecrets =
    file: defaults: keyMap:
    keyMap
    |> builtins.mapAttrs (
      _name: key:
      defaults
      // {
        sopsFile = secretsDir + "/${file}";
        inherit key;
      }
    );

  # cv_pipeline_mailbox_password (2026-10-27, recut-10 T2; ROTATED
  # 2026-11-10): a Stalwart APP PASSWORD (minted via admin JMAP
  # x:AppPassword/set on the pbx loopback), NOT a plain password — the
  # pbx OIDC flip (2026-11-06) kills plain-password Basic auth, which
  # 401'd every CV reply-loop poll for four days until the rotation. The
  # applications@larsartmann.cloud account is provisioned (pbx-artmann
  # hosts/pbx/mail.nix plan). Rotation runbook (never hand-edit the
  # value): mint app password via admin JMAP → sops set this key →
  # restart cv-server / deploy; destroy the old object via
  # x:AppPassword/set destroy. 0.16 recipe (2026-11-18, pim-sync mint
  # live-proven): the JMAP envelope RENAMED — "methodCalls" not
  # "methods", capability urn:stalwart:jmap, method x:AppPassword/set,
  # and accountId at the SET-ARGS level {"accountId":"<principal-id>",
  # "create":{...}} / "destroy":["<id>"]; the old methods-envelope body
  # 400s notRequest. Admin cross-account mint works (accountId honored
  # for x:AppPassword/set); principal ids come from x:Principal/get.
  # Full recipe incl. revocation: CV
  # docs/planning/2026-11-10_01-45_centralized-project-email-plan.md §3.
  # History: the declaring session left the key unset with every deploy
  # wedged behind the sops-key-audit gate — briefly shipped as a
  # stage-guarded OFF declaration until the key landed same day.
  cvMailboxStaged = true;
in
{
  flake.nixosModules.sops =
    {
      config,
      lib,
      ...
    }:
    let
      cfg = config.services.sops-config;
      inherit (config.users) primaryUser;
      svcEnabled = name: (config.services.${name} or { }).enable or false;
    in
    {
      options.services.sops-config = {
        enable = lib.mkEnableOption "sops-nix secret definitions for SystemNix services";
      };

      config = lib.mkIf cfg.enable {
        sops = {
          defaultSopsFile = lib.path.append secretsDir "secrets.yaml";
          age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
          gnupg.sshKeyPaths = [ ];

          # Each block is guarded by the service or account that consumes it:
          # a host without the consumer neither declares the secret nor needs
          # to decrypt its file (rpi3-dns decrypts two files only).
          secrets =
            { }
            // lib.optionalAttrs (svcEnabled "forgejo") (
              mkSecrets "secrets.yaml"
                {
                  owner = primaryUser;
                  group = "users";
                  restartUnits = [
                    "forgejo-github-sync.service"
                  ];
                }
                [
                  "github_token"
                  "github_user"
                ]
            )
            // lib.optionalAttrs (svcEnabled "pocket-id") (
              mkSecrets "pocket-id.yaml"
                {
                  owner = "pocket-id";
                  group = "pocket-id";
                  restartUnits = [ "pocket-id.service" ];
                }
                [
                  "pocket_id_encryption_key"
                  "pocket_id_static_api_key"
                  "pocket_id_smtp_password"
                ]
            )
            // lib.optionalAttrs (svcEnabled "oauth2-proxy") {
              oauth2_proxy_client_secret = {
                sopsFile = lib.path.append secretsDir "pocket-id.yaml";
                owner = "oauth2-proxy";
                group = "oauth2-proxy";
                restartUnits = [ "oauth2-proxy.service" ];
              };
              oauth2_proxy_cookie_secret = {
                sopsFile = lib.path.append secretsDir "pocket-id.yaml";
                owner = "oauth2-proxy";
                group = "oauth2-proxy";
                restartUnits = [ "oauth2-proxy.service" ];
              };
            }
            // lib.optionalAttrs (svcEnabled "immich") {
              immich_oauth_client_secret = {
                sopsFile = lib.path.append secretsDir "pocket-id.yaml";
                owner = "immich";
                group = "immich";
                restartUnits = [ "immich-server.service" ];
              };
            }
            // lib.optionalAttrs (svcEnabled "paperless") {
              paperless_admin_password = {
                sopsFile = lib.path.append secretsDir "paperless.yaml";
                # Root-owned: paperless-scheduler reads it via systemd
                # LoadCredential (PID 1 reads the file, not the service user).
                restartUnits = [ "paperless-scheduler.service" ];
              };
            }
            // {
              # The CA cert is PUBLIC material (every browser trust store gets
              # a copy by design). It MUST be world-readable: the
              # dnsblockd-cert-import USER unit runs certutil as the session
              # user, and Firefox policies read the same path at startup.
              # root:root 0400 made both fail with EACCES (certutil exit 255,
              # 2026-08-22 boot).
              dnsblockd_ca_cert = {
                sopsFile = lib.path.append secretsDir "dnsblockd-certs.yaml";
                mode = "0444";
              };
              dnsblockd_ca_key = {
                sopsFile = lib.path.append secretsDir "dnsblockd-certs.yaml";
                mode = "0400";
              };
            }
            // lib.optionalAttrs (svcEnabled "caddy") {
              dnsblockd_server_cert = {
                sopsFile = lib.path.append secretsDir "dnsblockd-certs.yaml";
                owner = "caddy";
                group = "caddy";
              };
              dnsblockd_server_key = {
                sopsFile = lib.path.append secretsDir "dnsblockd-certs.yaml";
                owner = "caddy";
                group = "caddy";
                mode = "0400";
              };
            }
            // lib.optionalAttrs (svcEnabled "hermes") (
              mkKeyedSecrets "hermes.yaml"
                {
                  owner = "hermes";
                  group = "hermes";
                  restartUnits = [ "hermes.service" ];
                }
                {
                  hermes_discord_bot_token = "discord_bot_token";
                  hermes_glm_api_key = "glm_api_key";
                  hermes_minimax_api_key = "minimax_api_key";
                  hermes_xiaomi_api_key = "xiaomi_api_key";
                  hermes_fal_key = "fal_key";
                  hermes_firecrawl_api_key = "firecrawl_api_key";
                }
            )
            // lib.optionalAttrs (svcEnabled "cvagent") (
              # cvagent's AI-extraction key (2026-11-04): the SAME z.ai GLM
              # coding-plan key as hermes (hermes.yaml glm_api_key) — second
              # consumer of one yaml key, the file-renamer/crush-daily
              # precedent. Runs as the primary user (unit User = lars), so
              # owner = primaryUser needs no guard beyond the service flag.
              mkKeyedSecrets "hermes.yaml"
                {
                  owner = primaryUser;
                  group = "users";
                  restartUnits = [ "cvagent-scan.service" ]; # renamed with the 2026-11-08 upstream delegation (combined scan+mesh unit)
                }
                {
                  cvagent_ai_api_key = "glm_api_key";
                }
            )
            // lib.optionalAttrs (svcEnabled "hermes") (
              # Read-only GitHub PAT for private-repo clones (T14, user
              # decision 2026-08-20: read-only, permanently no-push). Own
              # file because hermes.yaml is modifiable only with the host
              # age PRIVATE key — this one was created public-key-only, so
              # the user can `sops --set` the real token in after creating
              # a fine-grained PAT (Contents: Read-only). Ships as a
              # PLACEHOLDER: every consumer treats non-github_pat_/ghp_
              # values as "no token" and stays inert.
              mkKeyedSecrets "hermes-github-token.yaml"
                {
                  owner = "hermes";
                  group = "hermes";
                  restartUnits = [
                    "hermes.service"
                    "hermes-github-verify.service"
                  ];
                }
                {
                  hermes_github_read_token = "github_read_token";
                }
            )
            // lib.optionalAttrs (svcEnabled "stargazer-log") (
              # The GitHub token of the stars log: a fine-grained PAT that
              # reads public repositories (the census lists every stargazer
              # of every repository, which answers 401 to an anonymous
              # client). Own file, like hermes-github-token.yaml: created
              # public-key-only, so the user sets the real token after
              # minting the PAT. Ships as a PLACEHOLDER: the unit's launcher
              # exports a token only when the file holds one
              # (modules/nixos/services/stargazer-log.nix). Root-owned on
              # purpose: the unit takes it as a credential (PID 1 reads it).
              mkKeyedSecrets "stargazer-log.yaml"
                {
                  restartUnits = [ "stargazer-log.service" ];
                }
                {
                  stargazer_log_github_token = "github_token";
                }
            )
            // lib.optionalAttrs (svcEnabled "crush-daily") (
              mkSecrets "crush-daily.yaml" {
                owner = primaryUser;
                group = "users";
                restartUnits = [ "crush-daily.service" ];
              } [ "synthetic_api_key" ]
            )
            # Interactive crush provider keys (user sessions), relocated
            # 2026-08-31 out of the machine auth store
            # (~/.local/share/crush/crush.json) — plaintext keys readable by
            # every agent running as the user. Consumed by the HM crushrc
            # (`provider add --api-key "$(cat /run/secrets/<name>)"`), which
            # never persists the keys back. No restartUnits: read
            # interactively at crush session start. hyper stays store-owned
            # (OAuth refresh state, self-rotating — not a static key).
            #
            # Guard (2026-12-05): NOT "a primary user exists". rpi3-dns gets
            # a `lars` user for its desktop but must never decrypt AI keys
            # (owner policy: the Pi is recipient of exactly two sops files),
            # and sops-nix installs all declared secrets in one transaction,
            # so one undecryptable file would also drop its DNS failover
            # secrets. The host-visible consumer is the AI desktop stack:
            # quotaboard-env (below) renders zai_api_key and is gated on
            # services.crush-daily, as is the crush-daily.yaml sibling. The
            # Pi runs neither (its crush-update-providers timer needs no
            # key). The HM crushrc only reads these files when they exist
            # (crush_key disables an unprovisioned provider), so a host
            # without them keeps a working crush.
            // lib.optionalAttrs (svcEnabled "crush-daily") (
              mkSecrets "crush.yaml"
                {
                  owner = primaryUser;
                  group = "users";
                  mode = "0400";
                }
                [
                  "zai_api_key"
                  "gemini_api_key"
                  "minimax_api_key"
                ]
            )
            // lib.optionalAttrs (svcEnabled "audible-sync") (
              # The CI-proven minimal audible-cli auth shape: adp_token +
              # device_private_key — stable device credentials with NO
              # refresh-token rotation, so the rendered file is read-only
              # forever (audible-cli re-reads it each weekly run). Ships as
              # PLACEHOLDER; go-live checklist docs/services/audible-sync.md.
              mkSecrets "audible-sync.yaml" {
                owner = "audible-sync";
                group = "audible-sync";
              } [ "audible_sync_auth_json" ]
            )
            //
              lib.optionalAttrs (svcEnabled "home-assistant" && config.services.home-assistant.location.enable)
                (
                  # The home location of Home Assistant (docs/services/home-assistant.md
                  # "Location"). PLACEHOLDER values until the owner sets them
                  # (sops editor): a value that is not a number leaves the
                  # location alone, so Home Assistant starts either way.
                  mkSecrets "home-assistant.yaml"
                    {
                      owner = "hass";
                      group = "hass";
                    }
                    [
                      "home_assistant_latitude"
                      "home_assistant_longitude"
                      "home_assistant_elevation"
                    ]
                )
            // lib.optionalAttrs (svcEnabled "home-assistant" && config.services.home-assistant.zones.enable) (
              # The GPS zones of Home Assistant (docs/services/home-assistant.md
              # "Zones"): one key, home_assistant_zones, holds the zones as a
              # JSON array; the unit's preStart writes them into the zone
              # store. A missing or invalid secret leaves the zones alone.
              mkSecrets "home-assistant.yaml" {
                owner = "hass";
                group = "hass";
              } [ "home_assistant_zones" ]
            )
            // lib.optionalAttrs (svcEnabled "pim-sync") (
              # Flip scaffold (2026-11-10): keys landed WITH the file as
              # PLACEHOLDER values (audible-sync precedent) so the owner's
              # paste has a fixed target and sops-key-audit passes at the
              # enable flip. Token files are SEEDS — the upstream seedScript
              # copies them only into empty slots; runtime state owns them
              # after the first refresh (7-day-rotation lesson). Ladder:
              # docs/services/pim-sync.md.
              mkSecrets "pim-sync.yaml"
                {
                  owner = "pim-sync";
                  group = "pim-sync";
                  restartUnits = [ "pim-sync.service" ];
                }
                [
                  "pim_sync_oauth_client_secret"
                  "pim_sync_token_personal"
                  "pim_sync_token_work"
                  "pim_sync_token_personal_calendar"
                  "pim_sync_token_work_calendar"
                  "pim_sync_stalwart_dav_user"
                  "pim_sync_stalwart_dav_pass"
                ]
              # Seed-dir path overrides moved to the wrapper (2026-11-10,
              # single-source: they live next to services.pim-sync.tokenSeedDir
              # so one rename flips them together).
              //
                # Dashboard bearer token (fleet rows 2026-11-19): a SEPARATE
                # mkSecrets because rotation restarts a DIFFERENT unit —
                # token-rotation ruling 2026-11-19: a sops redeploy bounces
                # pim-sync-ui.service, which re-reads the token at boot (no
                # SIGHUP/hot-reload build). Path override lives in the
                # wrapper next to the seed overrides. Value ships as
                # PLACEHOLDER; the owner pastes `openssl rand -hex 32`
                # interactively (never a command line).
                mkSecrets "pim-sync.yaml" {
                  owner = "pim-sync";
                  group = "pim-sync";
                  restartUnits = [ "pim-sync-ui.service" ];
                } [ "pim_sync_ui_token" ]
            )
            // lib.optionalAttrs (svcEnabled "bank-sync") (
              # The AES key lives in its own file: bank-sync.yaml holds the
              # real Wise token plus the Mercury API key (EMPTY until the
              # owner pastes a token — bank-sync treats an empty env var as
              # "not configured" and skips the provider cleanly), and is
              # decryptable only with the host key
              # (root), so the encryption key was sops-encrypted to the
              # host age PUBLIC key in a separate file instead.
              mkSecrets "bank-sync.yaml"
                {
                  owner = "bank-sync";
                  group = "bank-sync";
                  restartUnits = [ "bank-sync.service" ];
                }
                [
                  "wise_api_key"
                  "mercury_api_key"
                ]
              // mkSecrets "bank-sync-encryption.yaml" {
                owner = "bank-sync";
                group = "bank-sync";
                restartUnits = [ "bank-sync.service" ];
              } [ "encryption_key" ]
            )
            // lib.optionalAttrs (svcEnabled "taskchampion-config") (
              mkSecrets "taskwarrior.yaml" {
                owner = primaryUser;
                group = "users";
              } [ "taskchampion_sync_encryption_secret" ]
            )
            // lib.optionalAttrs (svcEnabled "file-and-image-renamer") (
              mkKeyedSecrets "crush-daily.yaml"
                {
                  owner = primaryUser;
                  group = "users";
                  restartUnits = [ "file-and-image-renamer.service" ];
                }
                {
                  # Same encrypted key as crush-daily's synthetic_api_key, but
                  # owned by primaryUser so the HM user service can read it.
                  file_renamer_synthetic_api_key = "synthetic_api_key";
                }
            )
            // lib.optionalAttrs (svcEnabled "openseo") (
              mkSecrets "openseo.yaml"
                {
                  owner = "root";
                  group = "root";
                  restartUnits = [ "openseo.service" ];
                }
                (
                  [ "dataforseo_api_key" ]
                  ++ lib.optionals config.services.openseo.googleSearchConsole.enable [
                    "google_client_id"
                    "google_client_secret"
                    "better_auth_secret"
                  ]
                  ++ lib.optionals config.services.openseo.aiFeatures.enable [
                    "openrouter_api_key"
                  ]
                )
            )
            # cloud_auth_token: single tenant-level API key shared by ALL monitor365
            # consumers (server bootstrap, unified agent).  The same YAML key is
            # materialised as a sops secret entry owned by the monitor365-server
            # system user.
            # Server + agent secrets — owned by dedicated system user
            // lib.optionalAttrs (svcEnabled "monitor365-server") (
              mkSecrets "monitor365.yaml"
                {
                  owner = "monitor365-server";
                  group = "monitor365-server";
                  restartUnits = [
                    "monitor365-server.service"
                    "monitor365.service"
                  ];
                }
                [
                  "server_jwt_secret"
                  "cloud_auth_token"
                ]
            )
            //
              lib.optionalAttrs
                (
                  svcEnabled "signoz"
                  || svcEnabled "gatus-config"
                  || svcEnabled "discordsync"
                  || svcEnabled "papdashboard"
                )
                (
                  mkSecrets "signoz.yaml" {
                    owner = "root";
                    group = "root";
                    restartUnits = [
                      "signoz-provision.service"
                      "gatus.service"
                    ]
                    ++ lib.optional (svcEnabled "discordsync") "discordsync.service"
                    ++ lib.optional (svcEnabled "papdashboard") "papdashboard.service";
                  } [ "discord_alert_webhook_url" ]
                )
            // lib.optionalAttrs (svcEnabled "papdashboard") (
              mkSecrets "papdashboard.yaml" {
                owner = "root";
                group = "root";
                restartUnits = [ "papdashboard.service" ];
              } [ "papdashboard_api_key" ]
            )
            // lib.optionalAttrs (svcEnabled "papdashboard") (
              # Federation peer key (two-node posture, plan 2026-11-16 00-37):
              # the SAME key pbx-artmann's replica validates on its keyed
              # /api/federation/events route (it doubles as the replica's
              # PAP_API_KEY — one machine key guards all keyed routes). Own
              # file so creating/rotating it never needs the age private key
              # against the papdashboard.yaml blob (fresh-file sops -e is
              # public-key-only).
              mkSecrets "papdashboard-federation.yaml" {
                owner = "root";
                group = "root";
                restartUnits = [ "papdashboard.service" ];
              } [ "papdashboard_federation_key" ]
            )
            // lib.optionalAttrs (svcEnabled "papdashboard") (
              # Dedicated insights-channel webhook (channel 1539383848549486632) —
              # raw Gatus alerts keep the shared discord_alert_webhook_url, so
              # the two streams land in two different Discord channels.
              mkSecrets "papdashboard-discord.yaml" {
                owner = "root";
                group = "root";
                restartUnits = [ "papdashboard.service" ];
              } [ "papdashboard_insights_webhook_url" ]
            )
            // lib.optionalAttrs (svcEnabled "tq-agent-pool") (
              # tq write API bearer token (systemd.services.tq-api): gates
              # POST /api/v1/tasks + /api/v1/errors (the ADR-0021 incident
              # pipeline the gatus-alert-relay sink and the
              # problems.<domain> browser beacon feed). Consumers read it
              # through the tq-api-env template (root-owned 0400, injected
              # env — the tq-api / relay / caddy units never see the file).
              mkSecrets "tq.yaml" {
                owner = "root";
                group = "root";
                restartUnits = [ "tq-api.service" ];
              } [ "tq_api_token" ]
            )
            // lib.optionalAttrs (svcEnabled "discordsync") (
              mkSecrets "discordsync.yaml"
                {
                  owner = "discordsync";
                  group = "discordsync";
                  restartUnits = [ "discordsync.service" ];
                }
                [
                  "discordsync_discord_token"
                  "discordsync_turso_url"
                  "discordsync_turso_auth_token"
                ]
            )
            //
              lib.optionalAttrs
                (svcEnabled "discordsync" && (config.services.discordsync.gcsBucket or null) != null)
                {
                  discordsync_gcs_credentials = {
                    sopsFile = lib.path.append secretsDir "discordsync.yaml";
                    owner = "discordsync";
                    group = "discordsync";
                    restartUnits = [ "discordsync.service" ];
                  };
                }
            //
              # discordsync_immich_api_key REMOVED 2026-10-25: the Immich
              # lookup key is now minted by the shared root converger
              # immich-api-key-provision via
              # services.immich.apiKeys.discordsync-lookup (direct api_key
              # table insert via peer-auth postgres — no secret exists to
              # store; see docs/services/discordsync.md "Immich
              # cross-archive" section).
              lib.optionalAttrs (svcEnabled "dns-failover") (
                mkSecrets "dns-failover.yaml" { } [ "vrrp_auth_password" ]
              )
            // lib.optionalAttrs (svcEnabled "cv-server") (
              # Root-owned raw secret; the service consumes the "cv-env"
              # template (owner cv) which interpolates the placeholder.
              # cv_evaluation_citizenships: ISO-3166 alpha-2 comma string
              # (e.g. "de") feeding CV_EVALUATION_CITIZENSHIPS — the D5.1
              # carve-out that stops SÜG/NATO clearance demands from
              # categorically skipping for an operator whose citizenship
              # CAN obtain them (PII → sops only, never a tracked config
              # file; staged 2026-09-15 with the defense-portal bundle).
              mkSecrets "cv.yaml"
                {
                  owner = "root";
                  group = "root";
                  restartUnits = [
                    "cv-server.service"
                    "cv-agent.service"
                  ];
                }
                (
                  [
                    "cv_api_key"
                    "cv_evaluation_citizenships"
                    # Agent brain (2026-11-02, the funnel-needs-AI close-out):
                    # the z.ai GLM coding-plan key, copied from crush.yaml's
                    # zai_api_key via scripts/sops-copy-key.sh (same owner,
                    # same subscription; endpoint auth live-verified HTTP 200
                    # against https://api.z.ai/api/coding/paas/v4 before the
                    # copy). Feeds CV_AGENT_API_KEY in the cv-env template;
                    # a single key enables the brain (assess/pass/chat/
                    # lesson distill + the STEER loop) and kills the
                    # BrainHealth dark-brain warn row.
                    "cv_agent_api_key"
                    # openaicompat chat key (2026-11-02, owner order —
                    # supersedes the same-day disable): the Synthetic API
                    # key, copied from crush-daily.yaml's synthetic_api_key
                    # via scripts/sops-copy-key.sh (auth + a syn:large:text
                    # completion live-verified HTTP 200 pre-copy). Feeds
                    # OPENAICOMPAT_API_KEY in the cv-env template;
                    # chat.enabled lands in the SAME commit (FLIP-TIMING:
                    # never enable without the key — the 2026-11-02 warn
                    # class was exactly enabled-with-empty-key).
                    "cv_openaicompat_api_key"
                  ]
                  # Funnel reply-loop mailbox (2026-10-27, recut-10 T2;
                  # key set + rotated 2026-11-10 — doctrine comment atop
                  # this file): guarded by cvMailboxStaged — a
                  # declared-but-missing key hard-blocks eval
                  # (sops-key-audit, the mail-relay placeholder
                  # precedent; the CV poller stays inert without the env
                  # var, so the unit itself is safe).
                  ++ lib.optionals cvMailboxStaged [ "cv_pipeline_mailbox_password" ]
                )
            )
            // lib.optionalAttrs (svcEnabled "cv-server") (
              # go-credentials-store master key (2026-11-06, A.Team
              # stored-login): base64 32B, generated at file-creation time and
              # encrypted ONLY with the host age PUBLIC key (the
              # bank-sync-encryption.yaml pattern — cv.yaml itself needs the
              # host PRIVATE key / sudo to modify, so a NEW key rides its own
              # public-key-only file). Root-owned raw secret; the service
              # consumes CREDENTIALS_MASTER_KEY_V1 via the "cv-env" template.
              # CV's env-wins precedence (internal/credentials/store.go
              # resolveMasterKeys) reads this BEFORE the
              # master-key-v1.b64 state-file fallback, so rotation = sops-set
              # a new value + rebuild. Losing it = every sealed credential in
              # /var/lib/cv/data/credentials-store becomes undecryptable
              # (they re-seed via the admin UI; the funnel itself never
              # depends on the store).
              mkSecrets "cv-credentials-store.yaml" {
                owner = "root";
                group = "root";
                restartUnits = [
                  "cv-server.service"
                  "cv-agent.service"
                ];
              } [ "cv_credentials_master_key" ]
            )
            // lib.optionalAttrs (svcEnabled "inboxclean") (
              # Raw Google OAuth client credentials.json; the upstream module's
              # ExecStartPre seed script runs as User=inboxclean and copies it
              # into /var/lib/inboxclean/credentials.json on every start.
              mkSecrets "inboxclean.yaml" {
                owner = "inboxclean";
                group = "inboxclean";
                restartUnits = [
                  "inboxclean-web.service"
                  "inboxclean-sync.service"
                ];
              } [ "inboxclean_gmail_credentials" ]
            )
            // lib.optionalAttrs (svcEnabled "inboxclean") (
              # Paperless REST API token for InboxClean's Gmail-attachment
              # archiving (uploads ride the sync hook). Nothing reads the
              # raw secret — the inboxclean-paperless-env and gatus-env
              # templates interpolate it for the inboxclean units and the
              # Gatus auth check. Ships as PLACEHOLDER; go-live = paste the
              # real token (paperless-manage drf_create_token) + flip
              # services.inboxclean.paperless.enable.
              mkSecrets "inboxclean-paperless.yaml" {
                owner = "root";
                group = "root";
                mode = "0400";
              } [ "paperless_api_token" ]
            )
            // lib.optionalAttrs (svcEnabled "inboxclean") (
              # Decrypt password for password-protected PDF attachments
              # (Polish bank statements). InboxClean's papersync decrypts
              # them with qpdf before upload — without it, Paperless-ngx
              # archives the statement with EMPTY content (pdftotext fails,
              # ocrmypdf refuses) and the doc is unsearchable. A PLACEHOLDER
              # value is inert by design (papersync skips decryption and
              # tags such uploads "encrypted"). Go-live = paste the bank's
              # PDF password: sudo sops platforms/nixos/secrets/inboxclean-decrypt.yaml
              mkSecrets "inboxclean-decrypt.yaml" {
                owner = "root";
                group = "root";
                mode = "0400";
                restartUnits = [
                  "inboxclean-web.service"
                  "inboxclean-sync.service"
                ];
              } [ "paperless_decrypt_password" ]
            )
            // lib.optionalAttrs (svcEnabled "attic-config") (
              # atticd runs with DynamicUser=true (nixpkgs module default), so the
              # "atticd" user does NOT exist at sops-decrypt time and cannot own
              # files — same constraint as Gatus. The EnvironmentFile is read by
              # systemd (PID 1, root) and the env vars injected into the atticd
              # process, so a root-owned file is correct and secure.
              mkSecrets "attic.yaml" {
                owner = "root";
                group = "root";
                restartUnits = [ "atticd.service" ];
              } [ "attic_token_rs256_secret_base64" ]
            )
            // lib.optionalAttrs (svcEnabled "browser-history") (
              mkSecrets "browser-history.yaml" {
                owner = "root";
                group = "root";
                restartUnits = [ "browser-history.service" ];
              } [ "browser_history_agent_token" ]
            )
            // lib.optionalAttrs (svcEnabled "google-sync") (
              # Full rclone.conf INI for the Drive mirror (token is a JSON blob —
              # a file, not an env var: systemd EnvironmentFile quote-stripping
              # around embedded double quotes is a footgun). Root-owned: the
              # sync unit runs as root to write /mnt/pool.
              mkSecrets "google-sync.yaml" {
                owner = "root";
                restartUnits = [ "google-sync.service" ];
              } [ "google_sync_rclone_config" ]
            )
            //
              # drive_paperless_immich_api_key REMOVED 2026-11-16: the
              # Drive-image key moved onto the shared Immich converger
              # (services.immich.apiKeys.drive-paperless — see
              # modules/nixos/services/drive-paperless.nix); no human
              # transports an Immich key anymore.
              lib.optionalAttrs (svcEnabled "mail-relay") (
                # Upstream submission credential for the Postfix null client
                # (mail-relay.nix). Ships as a PLACEHOLDER — go-live is an
                # interactive `sudo sops platforms/nixos/secrets/mail-relay.yaml`
                # (paste the Resend re_... API key as mail_relay_password), then
                # postfix restarts via the template's restartUnits. Raw secret is
                # root-owned: only the rendered template (owner postfix) is read
                # by the daemon.
                mkSecrets "mail-relay.yaml" {
                  owner = "root";
                  group = "root";
                  restartUnits = [ "postfix.service" ];
                } [ "mail_relay_password" ]
              )
            // lib.optionalAttrs (svcEnabled "offsite-borg") (
              # Offsite Borg leg (platforms/nixos/system/backup.nix): the
              # passphrase (repokey-blake2 recovery secret), the dedicated
              # StorageBox SSH key (pubkey in docs/services/offsite-borg.md),
              # and the pinned StorageBox host key (placeholder = fail-closed
              # on any host key until go-live pins it). All root-owned: the
              # borg job runs as root. Rotation restarts the job unit; the
              # borg-env template carries the BORG_REPO target.
              (mkSecrets "borg.yaml"
                {
                  owner = "root";
                  group = "root";
                  mode = "0400";
                  restartUnits = [ "borgbackup-job-hetzner.service" ];
                }
                [
                  "borg_password"
                  "borg_known_hosts"
                  "borg_repo"
                ]
              )
              // (mkKeyedSecrets "borg.yaml"
                {
                  owner = "root";
                  group = "root";
                  mode = "0400";
                }
                {
                  # The raw value of the borg_ssh_key key sits off the consumer
                  # path: the borg-ssh-key template below owns
                  # /run/secrets/borg_ssh_key, newline-terminated.
                  borg_ssh_key_raw = "borg_ssh_key";
                }
              )
            )
            // lib.optionalAttrs (svcEnabled "touchbase") (
              # touchbase (modules/nixos/services/touchbase.nix): the sender
              # block of its letters and the three Pingen credentials, all
              # five read by the daemon through the touchbase-env template
              # below. PLACEHOLDER until the owner fills them: the unit's
              # ExecCondition keeps it skipped in dryRun = false while a
              # value is one. Owned by the service account; a change restarts
              # the daemon (runbook docs/services/touchbase.md).
              mkSecrets "touchbase.yaml"
                {
                  owner = "touchbase";
                  group = "touchbase";
                  mode = "0400";
                  restartUnits = [ "touchbase.service" ];
                }
                [
                  "touchbase_sender_name"
                  "touchbase_sender_lines"
                  "touchbase_pingen_client_id"
                  "touchbase_pingen_client_secret"
                  "touchbase_pingen_organisation_id"
                ]
            )
            // lib.optionalAttrs (svcEnabled "grimmory") {
              grimmory_db_password = {
                sopsFile = lib.path.append secretsDir "grimmory.yaml";
                restartUnits = [ "grimmory.service" ];
              };
              grimmory_admin_password = {
                sopsFile = lib.path.append secretsDir "grimmory.yaml";
                restartUnits = [ "grimmory-provision.service" ];
              };
            }
            // lib.optionalAttrs (svcEnabled "storbi" && svcEnabled "grimmory") {
              # storbi's dedicated Grimmory library account: grimmory-provision
              # converges the local user, and the storbi unit receives the same
              # password through the storbi-env template. Root-owned because
              # systemd reads the EnvironmentFile as PID 1 and the provisioner
              # reads it through LoadCredential.
              storbi_grimmory_password = {
                sopsFile = lib.path.append secretsDir "storbi.yaml";
                owner = "root";
                group = "root";
                mode = "0400";
                restartUnits = [
                  "grimmory-provision.service"
                  "storbi.service"
                ];
              };
            };

          templates =
            lib.optionalAttrs (svcEnabled "forgejo") {
              "forgejo-sync.env" = {
                owner = primaryUser;
                group = "users";
                content = lib.generators.toKeyValue { } {
                  GITHUB_TOKEN = config.sops.placeholder.github_token;
                  GITHUB_USER = config.sops.placeholder.github_user;
                };
              };
            }
            // lib.optionalAttrs (svcEnabled "storbi" && svcEnabled "grimmory") {
              # storbi's Grimmory credentials. The URL, username and currency
              # are non-secret and live in services.storbi.environment; the
              # password arrives only through this rendered EnvironmentFile.
              "storbi-env" = {
                owner = "root";
                group = "root";
                mode = "0400";
                restartUnits = [ "storbi.service" ];
                content = lib.generators.toKeyValue { } {
                  STORBI_GRIMMORY_PASSWORD = config.sops.placeholder.storbi_grimmory_password;
                };
              };
            }
            // lib.optionalAttrs (svcEnabled "hermes") {
              "hermes-env" = {
                owner = "hermes";
                group = "hermes";
                mode = "0400";
                restartUnits = [ "hermes.service" ];
                content = lib.generators.toKeyValue { } {
                  DISCORD_BOT_TOKEN = config.sops.placeholder.hermes_discord_bot_token;
                  GLM_API_KEY = config.sops.placeholder.hermes_glm_api_key;
                  MINIMAX_API_KEY = config.sops.placeholder.hermes_minimax_api_key;
                  XIAOMI_API_KEY = config.sops.placeholder.hermes_xiaomi_api_key;
                  FAL_KEY = config.sops.placeholder.hermes_fal_key;
                  FIRECRAWL_API_KEY = config.sops.placeholder.hermes_firecrawl_api_key;
                  HERMES_GITHUB_READ_TOKEN = config.sops.placeholder.hermes_github_read_token;
                };
              };
            }
            // lib.optionalAttrs (svcEnabled "cvagent") {
              # AI key for the cvagent timer's --ai extraction. OPENAI_API_KEY
              # (not CVAGENT_-prefixed) is read directly by cvagent, outside
              # the koanf namespace — the CVAGENT_* env trap does not apply.
              "cvagent-env" = {
                owner = primaryUser;
                group = "users";
                mode = "0400";
                restartUnits = [ "cvagent-scan.service" ]; # renamed with the 2026-11-08 upstream delegation (combined scan+mesh unit)
                content = lib.generators.toKeyValue { } {
                  OPENAI_API_KEY = config.sops.placeholder.cvagent_ai_api_key;
                };
              };
            }
            // lib.optionalAttrs (svcEnabled "projects-management-automation") {
              # No AI provider keys by default: the daemon's provider chain runs
              # against the local FastFlowLM (OPENAI_BASE_URL in
              # projects-management-automation.nix). MINIMAX_API_KEY lived here
              # until 2026-09-02: minimax's Token Plan exhausted (429 billing
              # state) on 2026-08-22 and the dead-first-provider burned ~3,800
              # failed commits over 11 days while the local provider sat unused
              # behind a stale go-commit pin. Do not re-add external provider
              # keys here without a fallback plan (heuristic fallback + the
              # "PMA Commit Health" gatus check catch this class now).
              "pma-env" = {
                owner = primaryUser;
                group = "users";
                restartUnits = [ "projects-management-automation.service" ];
                content = "";
              };
            }
            // lib.optionalAttrs (svcEnabled "monitor365-server") {
              "monitor365-server-env" = {
                owner = "monitor365-server";
                group = "monitor365-server";
                restartUnits = [ "monitor365-server.service" ];
                content = lib.generators.toKeyValue { } {
                  MONITOR365_SERVER__JWT_SECRET = config.sops.placeholder.server_jwt_secret;
                  # Behind Caddy every request arrives from 127.0.0.1; without
                  # proxy-header trust the per-IP rate limiters collapse ALL
                  # clients into one 10/60s bucket and a normal SSO login trips
                  # 429s on /v1/auth/* (live 2026-10-25). Caddy sends
                  # X-Forwarded-For; trust it so buckets key per real client IP.
                  MONITOR365_SERVER__TRUST_PROXY_HEADERS = "true";
                };
              };
            }
            // lib.optionalAttrs (svcEnabled "openseo") {
              "openseo-env" = {
                owner = "root";
                group = "root";
                mode = "0400";
                restartUnits = [ "openseo.service" ];
                content = lib.generators.toKeyValue { } (
                  {
                    DATAFORSEO_API_KEY = config.sops.placeholder.dataforseo_api_key;
                  }
                  // lib.optionalAttrs config.services.openseo.googleSearchConsole.enable {
                    GOOGLE_CLIENT_ID = config.sops.placeholder.google_client_id;
                    GOOGLE_CLIENT_SECRET = config.sops.placeholder.google_client_secret;
                    BETTER_AUTH_SECRET = config.sops.placeholder.better_auth_secret;
                  }
                  // lib.optionalAttrs config.services.openseo.aiFeatures.enable {
                    OPENROUTER_API_KEY = config.sops.placeholder.openrouter_api_key;
                  }
                );
              };
            }
            // lib.optionalAttrs (svcEnabled "crush-daily") {
              "crush-daily-env" = {
                owner = primaryUser;
                group = "users";
                mode = "0400";
                restartUnits = [ "crush-daily.service" ];
                content = lib.generators.toKeyValue { } {
                  CRUSH_DAILY_LLM_API_KEY = config.sops.placeholder.synthetic_api_key;
                };
              };
            }
            // lib.optionalAttrs (svcEnabled "crush-daily") {
              # quotaboard (2026-11-03): the AI-quota dashboard's provider keys
              # are the SAME subscription keys the rest of the machine already
              # holds — crush.yaml zai_api_key (the GLM coding-plan key) and
              # crush-daily.yaml synthetic_api_key (endpoint-verified pre-copy
              # for cv_openaicompat_api_key, sops.nix cv block). No new owner
              # secret needed; this template just re-renders both into one
              # user-readable EnvironmentFile. Guarded by the synthetic_api_key
              # provisioning condition itself (svcEnabled "crush-daily"):
              # quotaboard is a HOME service (quickshell.nix) svcEnabled cannot
              # see, and the desktop always enables it — but rpi3-dns runs
              # neither, and its toplevel eval died on the missing placeholder
              # (found 2026-11-05 by the standalone rpi3-dns eval). The
              # template renders exactly where its key material exists. No
              # restartUnits: those target SYSTEM units; the home-level
              # quotaboard.service picks the env up on HM switch or re-login.
              "quotaboard-env" = {
                owner = primaryUser;
                group = "users";
                mode = "0400";
                content = lib.generators.toKeyValue { } {
                  ZAI_API_KEY = config.sops.placeholder.zai_api_key;
                  SYNTHETIC_API_KEY = config.sops.placeholder.synthetic_api_key;
                };
              };
            }
            // lib.optionalAttrs (svcEnabled "taskchampion-config") {
              # Rendered as a taskrc fragment and pulled in through `include`,
              # so the secret never lands in the world-readable store copy of
              # taskrc. No restartUnits: `task` reads it on every invocation.
              "taskwarrior-sync-config" = {
                owner = primaryUser;
                group = "users";
                mode = "0400";
                content = "sync.encryption_secret=${config.sops.placeholder.taskchampion_sync_encryption_secret}";
              };
            }
            // lib.optionalAttrs (svcEnabled "bank-sync") {
              "bank-sync-env" = {
                owner = "bank-sync";
                group = "bank-sync";
                mode = "0400";
                restartUnits = [ "bank-sync.service" ];
                content = lib.generators.toKeyValue { } {
                  BANK_SYNC_WISE_API_KEY = config.sops.placeholder.wise_api_key;
                  # Mercury stays unconfigured (empty env var → provider
                  # skipped by `sync/canary --provider all`) until the owner
                  # pastes a read-only token from app.mercury.com/settings/tokens.
                  BANK_SYNC_MERCURY_API_KEY = config.sops.placeholder.mercury_api_key;
                  BANK_SYNC_SECURITY_ENCRYPTION_KEY = config.sops.placeholder.encryption_key;
                  # Not a secret, but every unit that archives into Paperless
                  # reads this one env file (2026-12-22): the address a new
                  # document's bank_sync_tx_url field points at, the Caddy
                  # vHost that serves the dashboard on the LAN and, through
                  # forward auth, from outside. Without it the stamp is
                  # skipped and the document carries no transaction address.
                  BANK_SYNC_DASHBOARD_PUBLIC_URL = "https://banksync.home.lan";
                };
              };
            }
            // lib.optionalAttrs (svcEnabled "gatus-config") {
              "gatus-env" = {
                owner = "root";
                group = "root";
                # gatus-alert-relay reads the SAME env file (DISCORD_WEBHOOK_URL
                # is its upstream) — a webhook rotation must restart it too.
                restartUnits = [
                  "gatus.service"
                  "gatus-alert-relay.service"
                ];
                content = lib.generators.toKeyValue { } (
                  {
                    DISCORD_WEBHOOK_URL = config.sops.placeholder.discord_alert_webhook_url;
                  }
                  // lib.optionalAttrs (svcEnabled "papdashboard") {
                    # Bearer key for the PapDashboard ingest custom alerting provider.
                    PAPDASHBOARD_INGEST_KEY = config.sops.placeholder.papdashboard_api_key;
                  }
                  // lib.optionalAttrs (svcEnabled "cv-server") {
                    # X-API-Key for the "CV Funnel Freshness" check: the same
                    # secret the cv-scan timer authenticates with, so gatus
                    # reads the guarded sse-stats endpoint.
                    CV_API_KEY = config.sops.placeholder.cv_api_key;
                  }
                  //
                    lib.optionalAttrs
                      (svcEnabled "inboxclean" && (config.services.inboxclean.paperless.enable or false))
                      {
                        # Paperless REST token for the "InboxClean Paperless
                        # Archive Auth" check — the SAME secret inboxclean-sync
                        # uploads attachments with, so the check fails exactly
                        # when the archiving credential is dead (401) or the
                        # API is unreachable.
                        PAPERLESS_TOKEN = config.sops.placeholder.paperless_api_token;
                      }
                );
              };
            }
            # P0 failure notifier (notify-failure-p0@, platforms
            # scheduled-tasks.nix): the shared Discord alert webhook, rendered
            # into a DEDICATED one-key template — same doctrine as
            # tq-agent-pool-env: the unit fires for arbitrary failing units, so
            # sharing gatus-env would leak every other service's secret into
            # each notification's process environment. Gated on BOTH the unit
            # existing (platform layer) and the secret being declared (hosts
            # without signoz/gatus/discordsync/papdashboard have neither).
            //
              lib.optionalAttrs
                (
                  config.systemd.services ? "notify-failure-p0@" && config.sops.secrets ? "discord_alert_webhook_url"
                )
                {
                  "notify-failure-p0-env" = {
                    owner = "root";
                    group = "root";
                    mode = "0400";
                    content = lib.generators.toKeyValue { } {
                      DISCORD_WEBHOOK_URL = config.sops.placeholder.discord_alert_webhook_url;
                    };
                  };
                }
            // lib.optionalAttrs (svcEnabled "papdashboard") {
              "papdashboard-env" = {
                owner = "root";
                group = "root";
                mode = "0400";
                restartUnits = [ "papdashboard.service" ];
                content = lib.generators.toKeyValue { } {
                  PAP_API_KEY = config.sops.placeholder.papdashboard_api_key;
                  # Insights go to their OWN Discord channel; raw Gatus alerts
                  # stay on the shared discord_alert_webhook_url channel.
                  PAP_DISCORD_WEBHOOK = config.sops.placeholder.papdashboard_insights_webhook_url;
                };
              };
            }
            # tq agent pool PapDashboard bridge (dead letters + budget
            # exhaustion → alerts). DELIBERATELY a dedicated template rendering
            # ONLY this key: the pool unit's environment is inherited by the
            # headless crush agents it spawns (arbitrary payloads), so sharing
            # papdashboard-env (PAP_DISCORD_WEBHOOK) or gatus-env would leak
            # other services' secrets into every agent process tree.
            // lib.optionalAttrs (svcEnabled "tq-agent-pool") {
              "tq-agent-pool-env" = {
                owner = "root";
                group = "root";
                mode = "0400";
                restartUnits = [ "tq-agent-pool.service" ];
                content = lib.generators.toKeyValue { } {
                  TQ_PAP_API_KEY = config.sops.placeholder.papdashboard_api_key;
                };
              };
              # tq-api-env: the write-API token shared by the three consumers
              # systemd injects it for — tq-api itself (auth), gatus-alert-relay
              # (incident sink auth) and caddy (problems.<domain> beacon route
              # header_up). Root-owned 0400 in all three cases: only PID 1 and
              # root services read it; tq-api's lars user gets it via
              # EnvironmentFile injection, never the file.
              "tq-api-env" = {
                owner = "root";
                group = "root";
                mode = "0400";
                restartUnits = [
                  "tq-api.service"
                  "gatus-alert-relay.service"
                  "caddy.service"
                ];
                content = lib.generators.toKeyValue { } {
                  TQ_API_TOKEN = config.sops.placeholder.tq_api_token;
                };
              };
            }
            // lib.optionalAttrs (svcEnabled "discordsync") {
              "discordsync-env" = {
                owner = "discordsync";
                group = "discordsync";
                mode = "0400";
                # The Immich lookup pair (IMMICH_URL/IMMICH_API_KEY) moved OUT
                # of this template 2026-10-25 — the provisioner oneshot renders
                # it into its own 0400 env file (direct api_key table insert;
                # see discordsync.nix). The verify unit reads that file too, so
                # no conditional restartUnits here anymore.
                restartUnits = [ "discordsync.service" ];
                content = lib.generators.toKeyValue { } {
                  DISCORD_TOKEN = config.sops.placeholder.discordsync_discord_token;
                  TURSO_URL = config.sops.placeholder.discordsync_turso_url;
                  TURSO_AUTH_TOKEN = config.sops.placeholder.discordsync_turso_auth_token;
                  # Self-alerting: the binary POSTs critical errors to this Discord webhook.
                  # Sourced from the shared signoz.yaml secret (always decrypted alongside).
                  DISCORDSYNC_WEBHOOK_URL = config.sops.placeholder.discord_alert_webhook_url;
                };
              };
            }
            // lib.optionalAttrs (svcEnabled "dns-failover") {
              "dns-failover-env" = {
                # Explicit owner: sops-nix's template assertions interpolate
                # `owner` into the message even when the assertion PASSES —
                # a null owner crashes `nix eval --json …config.assertions`.
                # uid/gid default to 0, so root:root preserves semantics.
                owner = "root";
                group = "root";
                mode = "0400";
                content = lib.generators.toKeyValue { } {
                  VRRP_AUTH_PASSWORD = config.sops.placeholder.vrrp_auth_password;
                };
              };
            }
            // lib.optionalAttrs (svcEnabled "cv-server") {
              "cv-env" = {
                owner = "cv";
                group = "cv";
                mode = "0400";
                restartUnits = [
                  "cv-server.service"
                  "cv-agent.service"
                ];
                content = lib.generators.toKeyValue { } (
                  {
                    # Guards mutating/admin API routes (X-API-Key header).
                    # Read/rotate: sudo sops platforms/nixos/secrets/cv.yaml
                    CV_API_KEY = config.sops.placeholder.cv_api_key;
                    # Agent brain (2026-11-02): z.ai GLM coding-plan key
                    # (cv_agent_api_key, copied from crush.yaml zai_api_key —
                    # endpoint auth verified pre-copy). Defaults pre-wire
                    # provider/model/base_url (openaicompat / glm-5.3-flash /
                    # https://api.z.ai/api/coding/paas/v4) — this ONE var
                    # enables the brain (CV runbook docs/operations/
                    # cv-agent-timer.md prerequisite 1).
                    CV_AGENT_API_KEY = config.sops.placeholder.cv_agent_api_key;
                    # 2026-09-08 runbook addendum: real z.ai latency + 429
                    # backpressure live-validated over the 1038-app store —
                    # 120s default is too tight for a full pass.
                    CV_AGENT_TIMEOUT = "300s";
                    # openaicompat chat (2026-11-02, owner order): the Synthetic
                    # key (cv_openaicompat_api_key, copied from crush-daily.yaml
                    # synthetic_api_key). Binds to openaicompat.api_key via
                    # bindSpecialEnvVars (accepts both OPENAICOMPAT_API_KEY and
                    # CV_OPENAICOMPAT_API_KEY; canonical = unprefixed, matches
                    # the llmsetup name). cv.nix carries base_url +
                    # chat.model=syn:large:text; HealthCheck is wiring-only
                    # (zero network calls), so enabled+keyed adds no warn row.
                    OPENAICOMPAT_API_KEY = config.sops.placeholder.cv_openaicompat_api_key;
                    # D5.1 citizenship carve-out (defense-market funnel):
                    # comma-joined ISO-3166 alpha-2 ("de") — SÜG/NATO-bearing
                    # rows stop categorical-skipping for obtainable regimes.
                    # Empty value = carve-out off (every clearance demand
                    # keeps skipping); CV parses it leniently either way.
                    CV_EVALUATION_CITIZENSHIPS = config.sops.placeholder.cv_evaluation_citizenships;
                    # CRM sync activation (2026-09-28 prep, live 2026-10-02):
                    # the value is the crm-server -api-token — declared as the
                    # crm_api_token secret in modules/nixos/services/crm.nix
                    # (encrypted in platforms/nixos/secrets/crm.yaml with the
                    # host age PUBLIC key — the bank-sync-encryption pattern —
                    # instead of cv.yaml, which needs the host PRIVATE key /
                    # sudo to modify; same value, different file). Runbook:
                    # crm repo docs/ops/CV-SYNC.md "Running it under systemd".
                    CV_CRM_API_KEY = config.sops.placeholder.crm_api_token;
                    # Funnel reply-loop mailbox (2026-10-27; rotated
                    # 2026-11-10): the Stalwart JMAP APP PASSWORD for
                    # pipeline.mailbox (username
                    # applications@larsartmann.cloud; account provisioned in
                    # the pbx-artmann hosts/pbx/mail.nix plan). Plain
                    # passwords are DEAD under the pbx OIDC flip — mint/rotate
                    # app passwords via admin JMAP (x:AppPassword/set), never
                    # webadmin password-set. Rotation: mint → sops set →
                    # restart/deploy (doctrine comment atop this file; CV plan
                    # doc §3). The poller self-enables once the account
                    # answers JMAP.
                  }
                  // lib.optionalAttrs cvMailboxStaged {
                    CV_PIPELINE_MAILBOX_PASSWORD = config.sops.placeholder.cv_pipeline_mailbox_password;
                  }
                );
              };

              # Store master key, SCOPED (2026-11-09, SUPERB plan P6): the key
              # used to live in cv-env, which cv-scan and cv-agent also read —
              # neither ever calls the credentials store, so the key was
              # over-exposed. Only cv-server and cv-relogin boot the store;
              # they and only they get this template.
              "cv-store-key-env" = {
                owner = "cv";
                group = "cv";
                mode = "0400";
                restartUnits = [
                  "cv-server.service"
                  "cv-relogin.service"
                ];
                content = lib.generators.toKeyValue { } {
                  # go-credentials-store master key (2026-11-06): env-wins
                  # over the master-key-v1.b64 state-file fallback. CV boots
                  # the store fail-closed when CV_CREDENTIALS_STORE_ENABLED=1
                  # and NO usable key resolves.
                  CREDENTIALS_MASTER_KEY_V1 = config.sops.placeholder.cv_credentials_master_key;
                };
              };
            }
            // lib.optionalAttrs (svcEnabled "attic-config") {
              # RS256 (RSA PEM PKCS1), NOT HS256 — the nixpkgs atticd module reads
              # ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64. Generate with:
              #   openssl genrsa -traditional 4096 | base64 -w0
              # root-owned: atticd is a DynamicUser (see secrets block above).
              "attic-env" = {
                owner = "root";
                group = "root";
                mode = "0400";
                restartUnits = [ "atticd.service" ];
                content = lib.generators.toKeyValue { } {
                  ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64 = config.sops.placeholder.attic_token_rs256_secret_base64;
                };
              };
            }
            // lib.optionalAttrs (svcEnabled "browser-history") {
              # Legacy v1 hex env token. The server keeps it as break-glass
              # (v1 env path = anonymous attribution); remote (non-co-located)
              # agents fall back to it too. The CO-LOCATED agent gets a real
              # user-attributed bh_ DB token via the
              # browser-history-agent-token-provision oneshot instead — the two
              # values MUST differ (resolveAgentAuth checks the env path first;
              # equal values short-circuit to anonymous). Root-owned: consumers
              # read it via systemd EnvironmentFile (PID 1, root).
              "browser-history-env" = {
                owner = "root";
                group = "root";
                mode = "0400";
                restartUnits = [
                  "browser-history.service"
                ];
                content = lib.generators.toKeyValue { } {
                  BROWSER_HISTORY_AGENT_TOKEN = config.sops.placeholder.browser_history_agent_token;
                };
              };
            }
            // lib.optionalAttrs (svcEnabled "mail-relay") {
              # SASL password map for the Postfix null client, rendered as a
              # postfix-readable texthash source ([host]:port user:password —
              # smtp_sasl_password_maps syntax). texthash (not hash:) reads
              # this file LIVE at lookup time: no postmap step that would
              # never re-run on secret rotation. The smtp client daemon runs
              # as mail_owner (postfix) and is NOT chrooted (nixpkgs master.cf
              # renders "-"), hence postfix:postfix 0400.
              "mail-relay-sasl" = {
                owner = "postfix";
                group = "postfix";
                mode = "0400";
                restartUnits = [ "postfix.service" ];
                content = "[${config.services.mail-relay.relayHost}]:${toString config.services.mail-relay.relayPort} ${config.services.mail-relay.smtpUsername}:${config.sops.placeholder.mail_relay_password}";
              };
            }
            //
              lib.optionalAttrs
                (svcEnabled "inboxclean" && (config.services.inboxclean.paperless.enable or false))
                {
                  # PAPERLESS_TOKEN for InboxClean's attachment archiving.
                  # Root-owned ON PURPOSE: systemd reads EnvironmentFile as PID 1
                  # (mail-relay-sasl rationale), the service user never needs it.
                  # Rotation restarts BOTH units so the next sync tick re-reads.
                  "inboxclean-paperless-env" = {
                    owner = "root";
                    group = "root";
                    mode = "0400";
                    restartUnits = [
                      "inboxclean-web.service"
                      "inboxclean-sync.service"
                    ];
                    content = ''
                      PAPERLESS_TOKEN=${config.sops.placeholder.paperless_api_token}
                      PAPERLESS_DECRYPT_PASSWORD=${config.sops.placeholder.paperless_decrypt_password}
                    '';
                  };
                }
            // lib.optionalAttrs (svcEnabled "dns-blocker") {
              # Retired 2026-08-21: the Bearer token (DNSBLOCKD_AUTH_TOKEN) was
              # dropped in favor of OIDC SSO as the only dashboard credential.
              # When Pocket ID grows machine credentials, provision them here.
            }
            // lib.optionalAttrs (svcEnabled "offsite-borg") {
              # Offsite Borg repo target (user@<storagebox-host>:backups/evo-x2).
              # Root-owned: systemd injects it as EnvironmentFile into the borg
              # job unit, where it overrides the unit's placeholder BORG_REPO.
              # The go-live tripwire greps this rendered file for PLACEHOLDER.
              "borg-env" = {
                owner = "root";
                group = "root";
                mode = "0400";
                restartUnits = [ "borgbackup-job-hetzner.service" ];
                content = lib.generators.toKeyValue { } {
                  BORG_REPO = config.sops.placeholder.borg_repo;
                };
              };
              # The StorageBox key the job, the key pre-flight and the restore
              # drill read, always newline-terminated: OpenSSH refuses a private
              # key file whose last line is not newline-terminated with a bare
              # "Load key: invalid format", and the stored borg_ssh_key value
              # has no final newline (stored 2026-11-03 through sops --set from a
              # sed-stripped value). The plain render failed every fire from
              # go-live to 2026-12-03 while a probe harness that re-added the
              # newline passed ("auth rc=0", 2026-11-04). One more newline on an
              # already-terminated value is harmless.
              "borg-ssh-key" = {
                path = "/run/secrets/borg_ssh_key";
                owner = "root";
                group = "root";
                mode = "0400";
                restartUnits = [ "borgbackup-job-hetzner.service" ];
                content = "${config.sops.placeholder.borg_ssh_key_raw}\n";
              };
            }
            // lib.optionalAttrs (svcEnabled "touchbase") {
              # The one environment file of touchbase.service (its
              # EnvironmentFile; upstream's option carries the path). The
              # sender lines are ONE comma-separated line, the form the
              # daemon splits (TOUCHBASE_SENDER_LINES): an environment file
              # has one value per line, so a postal address cannot be stored
              # with line breaks here.
              "touchbase-env" = {
                owner = "touchbase";
                group = "touchbase";
                mode = "0400";
                restartUnits = [ "touchbase.service" ];
                content = lib.generators.toKeyValue { } {
                  TOUCHBASE_SENDER_NAME = config.sops.placeholder.touchbase_sender_name;
                  TOUCHBASE_SENDER_LINES = config.sops.placeholder.touchbase_sender_lines;
                  PINGEN2_CLIENT_ID = config.sops.placeholder.touchbase_pingen_client_id;
                  PINGEN2_CLIENT_SECRET = config.sops.placeholder.touchbase_pingen_client_secret;
                  PINGEN2_ORGANISATION_ID = config.sops.placeholder.touchbase_pingen_organisation_id;
                };
              };
            };
        };
      };
    };
}
