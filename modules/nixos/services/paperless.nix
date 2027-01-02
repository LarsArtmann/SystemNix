# Runbook: docs/services/paperless.md
# Paperless-ngx 3.x document management (OCR, consume, archive, AI) on the
# mirrored pool. Layered on top of the nixpkgs services.paperless module:
#
#  - PostgreSQL (shared with Immich) via database.createLocally — peer-auth
#    unix socket, no password in any store path. Metadata leaves the
#    crash-sensitive SQLite behind while the library is still small.
#  - Tika + Gotenberg (configureTika) — Office documents and e-mail become
#    consumable, not just PDFs/images.
#  - Paperless AI (v3 flagship) on the local LLM (llama-chat through ai-meter,
#    services.paperless.llmUpstream): title/tag/correspondent suggestions,
#    AI chat, and — once the embedding model is pulled — semantic search over
#    the archive. All traffic stays on localhost.
#  - Trash: deletions park in ${dataDir}/trash for 30 days instead of
#    vanishing instantly.
#  - Barcode separation (PATCHT) + Code-39 ASN tagging for scanner workflows.
#  - Filename format {created_year}/{correspondent}/{title} (private-cloud
#    heritage) with REMOVE_NONE so empty correspondents don't litter paths.
#  - Layer 1 native OIDC SSO via Pocket ID (django-allauth openid_connect):
#    client registered in pocket-id.nix, secret bridged at runtime by the
#    paperless-oidc-setup oneshot, Caddy on plain reverse_proxy.
#  - Declarative dashboards (services.paperless-dashboard): saved views +
#    visibility provisioned through the REST API by the
#    paperless-dashboard-provision oneshot (create-only; UI edits stick), and
#    since 2026-12-30 the workflows the same way (the "Apply AI suggestions"
#    action included).
_: {
  flake.nixosModules.paperless =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (import ../../../lib/default.nix lib)
        harden
        mkPoolDirUnit
        ioTier
        onFailure
        ports
        serviceOneshotDefaults
        ;

      cfg = config.services.paperless;
      inherit (cfg) dataDir;
      pgBackupDir = "/mnt/pool/backups/paperless";
      # Native AI (title/tag/correspondent suggestions, the "Apply AI
      # suggestions" workflow action). llama-chat through ai-meter when the
      # meter is on, direct otherwise; FastFlowLM stays selectable for a host
      # that runs it. Until 2026-12-30 this endpoint named FastFlowLM's port
      # unconditionally, dead on evo-x2 since the owner directive of
      # 2026-11-05 (no FastFlowLM AI on this host), so every native AI call
      # failed at the connection.
      llamaChatPort = config.services.llama-chat.port or ports.llama-chat;
      # The Tika server paperless-ngx reads Office and e-mail files through;
      # the assertion below and the unit name the same derivation.
      tikaPackage = config.services.tika.package;
      gotenbergPackage = config.services.gotenberg.package;
      llamaChatAlias = config.services.llama-chat.alias or "qwen4-35b-a3b-uncensored";
      llmEndpoint =
        if aiMeterEnabled then
          "http://127.0.0.1:${toString ports.ai-meter}/v1/${cfg.llmUpstream}"
        else if cfg.llmUpstream == "llama-chat" then
          "http://127.0.0.1:${toString llamaChatPort}/v1"
        else
          "http://127.0.0.1:${toString ports.fastflowlm}/v1";
      # Forced only on the FastFlowLM route: a host without that module
      # (every VM test on the default route) never reads it.
      llmModel =
        if cfg.llmUpstream == "llama-chat" then llamaChatAlias else config.services.fastflowlm.model;
      aiMeterEnabled = config.services.ai-meter.enable or false;
      # Embeddings route through ai-meter when the metering proxy is on
      # (owner single-endpoint direction, 2026-10-27): the `llama-embeddings`
      # upstream fans out to the same bge-m3 instance, and the proxy key
      # arrives via the runtime-minted env file below. Direct :8848
      # otherwise (llama-server ignores Authorization).
      embeddingEndpoint =
        if aiMeterEnabled then
          "http://127.0.0.1:${toString ports.ai-meter}/v1/llama-embeddings"
        else
          "http://127.0.0.1:${toString ports.llama-embeddings}/v1";

      # ── Layer 1 native OIDC via Pocket ID ────────────────────────────────────
      # Optional-dependency refs (dns-blocker `or false` idiom): hosts
      # without the Pocket ID modules degrade to local-login-only instead of
      # failing eval. A silently-disabled bridge is caught by the Gatus
      # login-page condition + the post-deploy SSO-button smoke.
      oidcEnabled = config.services.pocket-id-config.enable or false;
      # The provisioner is what creates the OIDC client AND the admin group —
      # SSO only exists when it runs, so gate group declaration on it.
      oidcProvisionEnabled = config.services.pocket-id-config.provision.enable or false;
      pocketIdDataDir = config.services.pocket-id.dataDir or "/var/lib/pocket-id";
      oidcEnvFile = "/var/lib/paperless-oidc/pocket-id.env";

      # Pocket ID group whose membership grants Paperless superuser+staff.
      # The `groups` claim (emitted by Pocket ID ONLY when the client
      # requests the `groups` scope — claims_service.go) is mapped to Django
      # roles by paperless's allauth signal handler on every login
      # (paperless/signals.py). Single source of truth: the same name drives
      # the requested scope, the env mapping, and the group's declaration in
      # Pocket ID below.
      oidcAdminGroup = "paperless-admins";

      # Outbound email (share links, password-protected archives, account
      # mails) rides the central Postfix null-client relay. Off (VM tests,
      # relay-less hosts) → the PAPERLESS_EMAIL_* block below is omitted and
      # paperless keeps Django's inert localhost default (EMAIL_ENABLED false).
      mailRelayEnabled = config.services.mail-relay.enable or false;
      paperlessUnits = [
        "paperless-consumer.service"
        "paperless-scheduler.service"
        "paperless-task-queue.service"
        "paperless-web.service"
      ];

      rcfg = config.services.paperless-db-restore;

      # Provider config WITHOUT the secret (store-safe); the
      # paperless-oidc-setup bridge injects the secret at runtime via jq.
      # server_url is the bare issuer: allauth's wk_server_url() appends
      # /.well-known/openid-configuration when the URL doesn't already
      # contain /.well-known/ (allauth openid_connect/provider.py).
      # token_auth_method is pinned per the paperless v3 migration note —
      # allauth 65.x no longer guesses, and an unpinned method surfaces as
      # invalid_client at the token exchange, past every smoke check.
      oidcProvidersJson = pkgs.writeText "paperless-socialaccount-providers.json" (
        builtins.toJSON {
          openid_connect = {
            SCOPE = [
              "openid"
              "profile"
              "email"
              # Pocket ID emits the `groups` claim ONLY when this scope is
              # requested (claims_service.go); without it the claim is absent
              # and the role mapping below demotes every login. allauth's
              # oauth2 provider forwards SCOPE verbatim (oauth2/provider.py).
              "groups"
            ];
            OAUTH_PKCE_ENABLED = true;
            APPS = [
              {
                provider_id = "pocket-id";
                name = "Pocket ID";
                client_id = "paperless";
                secret = "__INJECTED_AT_RUNTIME__";
                settings = {
                  server_url = "https://auth.${config.networking.domain}";
                  token_auth_method = "client_secret_basic";
                };
              }
            ];
          };
        }
      );

      # The secret-carrying env file MUST NOT go through the nixpkgs module's
      # environmentFile option: the paperless-manage wrapper bash-`source`s # format:allow
      # that file, and bash strips the inner quotes of a raw JSON value
      # (VAR={"a":"b"} → {a:b}, verified empirically) — the corrupted value
      # then fails json.loads inside Django settings and breaks every manage
      # command incl. the daily exporter. systemd's EnvironmentFile parser
      # takes unquoted values literally, so the file is attached to the
      # units directly instead. "-" prefix = optional: an absent file
      # degrades to no-SSO instead of failing the unit.
      oidcEnvFragment = lib.optionalAttrs oidcEnabled {
        EnvironmentFile = [ "-${oidcEnvFile}" ];
      };

      # ai-meter proxy keys, attached like the OIDC env — EnvironmentFile
      # beats the dummy PAPERLESS_AI_LLM_*_API_KEY values in `environment`.
      # Two keys, one per consumer env var: the embeddings index
      # (paperless.env) and the native chat suggestions (paperless-ai.env,
      # 2026-12-30). Bare paths (no `-`): a missing mint fails loud instead
      # of silently 401-ing every call.
      aiMeterEnvFragment = lib.optionalAttrs aiMeterEnabled {
        EnvironmentFile = [
          "/run/ai-meter-keys/paperless.env"
          "/run/ai-meter-keys/paperless-ai.env"
        ];
      };
      # The mint must have run before any paperless unit reads its env.
      aiMeterUnitFragment = lib.optionalAttrs aiMeterEnabled {
        after = [ "ai-meter-keys.service" ];
        wants = [ "ai-meter-keys.service" ];
      };

      # ── Declarative dashboards (saved views) ────────────────────────────────
      # Paperless v3 moved dashboard visibility OUT of SavedView into
      # per-user UiSettings (migration 0014_savedview_visibility_to_ui_settings);
      # env vars cannot reach it. The paperless-dashboard-provision oneshot
      # drives the REST API instead — details on the unit below.
      dcfg = config.services.paperless-dashboard;

      # The declared views, as consumed by the provisioner script (jq).
      # A store path here means a spec change rewrites the unit file, which
      # switch-to-configuration restarts (oneshot+RemainAfterExit restarts
      # DO fire on unit-file diffs; only restartTriggers are inert).
      viewsJson = pkgs.writeText "paperless-dashboard-views.json" (builtins.toJSON dcfg.savedViews);

      # Declarative entity sets (2026-10-27, decision-triage plan T6 — the
      # SUPERB-restore drift class): tags + custom fields ensured
      # create-only BEFORE saved views resolve their rules, so a DB restore
      # that wipes them heals on the next provisioner run and a view never
      # ships with a dangling tag rule.
      ensureTagsJson = pkgs.writeText "paperless-dashboard-ensure-tags.json" (
        builtins.toJSON dcfg.ensureTags
      );
      ensureFieldsJson = pkgs.writeText "paperless-dashboard-ensure-fields.json" (
        builtins.toJSON dcfg.ensureCustomFields
      );
      # Document types ensured create-only (2026-10-29 audit): the archive had
      # THREE types total, so paperless-gpt's document-type prompt could only
      # ever answer Bill / Bank Receipt / Bank Statement for 1,781 untyped
      # documents. Types are pure vocabulary, so declaring them is safe.
      ensureDocTypesJson = pkgs.writeText "paperless-dashboard-ensure-doctypes.json" (
        builtins.toJSON dcfg.ensureDocumentTypes
      );
      # Tag matching hygiene: paperless's classifier trains on every tag whose
      # matching algorithm is AUTO (=6), and machine/lifecycle tags must never
      # auto-match (the 2026-09-06 empty-vocabulary incident). A restore can
      # bring legacy AUTO values back, so this is ENFORCED rather than merely
      # created: NONE (=0) is written whenever the live value differs.
      matchingNoneJson = pkgs.writeText "paperless-dashboard-matching-none.json" (
        builtins.toJSON dcfg.enforceTagMatchingNone
      );

      # Executed via `paperless-manage shell < file`: resolves the single
      # allauth SocialAccount-linked user (the Pocket ID SSO user). Any
      # failure (import error, missing table) prints nothing and the
      # provisioner degrades to admin with a WARN — never a crash.
      ownerResolverPy = pkgs.writeText "paperless-dashboard-owner-resolve.py" ''
        from allauth.socialaccount.models import SocialAccount
        from django.contrib.auth import get_user_model

        User = get_user_model()
        linked = list(
            User.objects.filter(socialaccount__isnull=False, is_active=True)
            .values_list("username", flat=True)
            .distinct()
            .order_by("username")
        )
        if len(linked) == 1:
            print("USER:" + linked[0])
        elif not linked:
            print("NONE")
        else:
            print("AMBIGUOUS:" + ",".join(linked))
      '';

      # Null-safe option embeds: interpolating a null option into the script
      # string would throw at eval time, so resolve emptiness in Nix first.
      ownerOpt = if dcfg.owner == null then "" else dcfg.owner;
      appTitleFlag = dcfg.appTitle != null;
      # File delivery keeps quoting hazards out of the script entirely.
      appTitleFile = pkgs.writeText "paperless-dashboard-app-title" (
        if dcfg.appTitle == null then "" else dcfg.appTitle
      );

      # ── Declarative workflows ──────────────────────────────────────────────
      # The declared workflows in the shape POST /api/workflows/ takes.
      # Trigger and action types are paperless's integer choices
      # (documents/models.py: WorkflowTriggerType 1 consumption started,
      # 2 document added, 3 document updated, 5 manual; WorkflowActionType
      # 8 apply AI suggestions), read at 3.6.2.
      workflowTriggerTypes = {
        consumption = 1;
        "document-added" = 2;
        "document-updated" = 3;
        manual = 5;
      };
      workflowsJson = pkgs.writeText "paperless-dashboard-workflows.json" (
        builtins.toJSON (
          map (wf: {
            inherit (wf) name order enabled;
            triggers = map (t: {
              type = workflowTriggerTypes.${t};
            }) wf.triggers;
            actions = map (a: {
              type = 8;
              ai_suggestion_fields = a.fields;
              ai_create_missing = a.createMissing;
              ai_overwrite_existing = a.overwriteExisting;
            }) wf.actions;
          }) dcfg.workflows
        )
      );
    in
    {
      options.services.paperless.llmUpstream = lib.mkOption {
        type = lib.types.enum [
          "llama-chat"
          "fastflowlm"
        ];
        default = "llama-chat";
        description = ''
          The local LLM behind paperless's native AI (title, tags and
          correspondent suggestions, the "Apply AI suggestions" workflow
          action, AI chat). Through ai-meter when it is enabled
          (/v1/<upstream>), direct otherwise. llama-chat takes its port and
          alias from services.llama-chat; fastflowlm takes its port from the
          registry and its model from services.fastflowlm.
        '';
      };
      options.services.paperless-dashboard = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Provision Paperless saved views (dashboard widgets + sidebar
            entries) declaratively via the paperless-dashboard-provision
            oneshot. Create-only: views that already exist under the same
            name are never modified or deleted, so manual UI edits and
            widget reordering survive every deploy.
          '';
        };

        owner = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = ''
            Paperless user owning the provisioned views. null auto-resolves
            at runtime: the single allauth SocialAccount-linked user (the
            Pocket ID SSO user) when exactly one exists, otherwise the
            admin superuser. The resolved owner is printed in the
            provisioner journal.
          '';
        };

        appTitle = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = ''
            Application title applied via PATCH /api/config/ (browser
            title, login page, dashboard header). Requires the admin
            superuser token (the config endpoint carries
            DjangoModelPermissions; the SSO owner may be a regular user).
            null leaves the title untouched. May not contain single quotes.
          '';
        };

        savedViews = lib.mkOption {
          type = lib.types.listOf (
            lib.types.submodule {
              options = {
                name = lib.mkOption {
                  type = lib.types.str;
                  description = "Saved view name; unique among the declared views (the create-only key).";
                };
                icon = lib.mkOption {
                  # SavedView.Icon.choices from the paperless 3.1.3 source
                  # (documents/models.py) — eval-time rejection instead of
                  # a runtime 400.
                  type = lib.types.enum [
                    "archive"
                    "bank"
                    "basket"
                    "bell"
                    "bookmark"
                    "boxes"
                    "briefcase"
                    "building"
                    "calculator"
                    "calendar"
                    "camera"
                    "card-checklist"
                    "cash"
                    "chat-left-text"
                    "check-circle"
                    "clipboard"
                    "clock-history"
                    "credit-card"
                    "download"
                    "envelope"
                    "exclamation-triangle"
                    "file-earmark"
                    "file-earmark-check"
                    "file-earmark-lock"
                    "file-earmark-medical"
                    "file-earmark-person"
                    "file-earmark-spreadsheet"
                    "file-text"
                    "files"
                    "folder"
                    "funnel"
                    "gear"
                    "globe2"
                    "hash"
                    "heart"
                    "house"
                    "inbox"
                    "journals"
                    "list-task"
                    "newspaper"
                    "paperclip"
                    "people"
                    "person"
                    "printer"
                    "receipt"
                    "safe"
                    "search"
                    "send"
                    "shop"
                    "stack"
                    "stars"
                    "tag"
                    "tags"
                    "telephone"
                    "truck"
                    "upc-scan"
                    "wallet2"
                  ];
                  default = "funnel";
                  description = "Icon (paperless SavedView.Icon choices).";
                };
                showOnDashboard = lib.mkOption {
                  type = lib.types.bool;
                  default = true;
                  description = "Add the view's widget to the owner's dashboard (API v9 legacy visibility = additive UiSettings merge).";
                };
                showInSidebar = lib.mkOption {
                  type = lib.types.bool;
                  default = true;
                  description = "List the view in the owner's sidebar.";
                };
                sortField = lib.mkOption {
                  type = lib.types.str;
                  default = "added";
                  description = "Sort field (free-form frontend key: added, created, title, correspondent, asn, ...).";
                };
                sortReverse = lib.mkOption {
                  type = lib.types.bool;
                  default = true;
                  description = "Sort descending (newest first).";
                };
                filterRules = lib.mkOption {
                  type = lib.types.listOf (
                    lib.types.submodule {
                      options = {
                        ruleType = lib.mkOption {
                          type = lib.types.ints.between 0 49;
                          description = ''
                            SavedViewFilterRule.RULE_TYPES id. Common:
                            5 = in inbox, 6 = has tag, 17 = does not have
                            tag, 19 = title or content contains,
                            43/44 = added from/to, 45/46 = created from/to.
                          '';
                        };
                        tagName = lib.mkOption {
                          type = lib.types.nullOr lib.types.str;
                          default = null;
                          description = "Resolve this tag NAME to its id at runtime (rule value = tag id as string). Unresolvable tags drop the rule with a warning.";
                        };
                        value = lib.mkOption {
                          type = lib.types.nullOr lib.types.str;
                          default = null;
                          description = "Literal rule value (text for contains rules, empty for inbox). Ignored when tagName is set.";
                        };
                      };
                    }
                  );
                  default = [ ];
                  description = "Filters defining the view. A view whose rules ALL fail to resolve is skipped (a rule-less view would show every document).";
                };
              };
            }
          );
          # Both target InboxClean papersync tags (documents/bank statements
          # archived by the Gmail pipeline); the "encrypted" tag marks
          # password-protected PDFs parked undecrypted (see docs/services/paperless.md).
          default = [
            {
              name = "Gmail Archive";
              icon = "envelope";
              filterRules = [
                {
                  ruleType = 6;
                  tagName = "gmail";
                }
              ];
            }
            {
              name = "Encrypted (needs attention)";
              icon = "exclamation-triangle";
              filterRules = [
                {
                  ruleType = 6;
                  tagName = "encrypted";
                }
              ];
            }
          ];
          description = "Saved views to provision on the owner's dashboard.";
        };

        # Declarative entities beyond views (2026-10-27, decision-triage
        # plan T6): the 2026-10-19 SUPERB restore silently wiped the
        # `faktura` tag, `paperless-gpt-auto`, and the Invoice number /
        # Issue date custom fields (live probe 2026-10-27; runbook DRIFT
        # box) — runtime-only entities are restore-fragile. Both lists are
        # ensured CREATE-ONLY (existing entities are never modified), the
        # same convergence discipline as savedViews.
        ensureTags = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = ''
            Tag names ensured to exist (created when missing) before saved
            views resolve their tag rules. Create-only: colors/matching of
            existing tags are never touched.
          '';
        };

        ensureCustomFields = lib.mkOption {
          type = lib.types.listOf (
            lib.types.submodule {
              options = {
                name = lib.mkOption {
                  type = lib.types.str;
                  description = "Custom field name; unique (the create-only key).";
                };
                data_type = lib.mkOption {
                  # CustomField.FieldDataType from the paperless 3.x source
                  # (documents/models.py). `select` is deliberately absent:
                  # option-ID values cannot match LLM answers and stay
                  # manual/workflow-assigned (runbook, accounting section).
                  type = lib.types.enum [
                    "string"
                    "url"
                    "date"
                    "boolean"
                    "integer"
                    "float"
                    "monetary"
                    "documentlink"
                  ];
                  description = "Field data type.";
                };
              };
            }
          );
          default = [ ];
          description = ''
            Custom fields ensured to exist (created when missing).
            Create-only: data_type of an existing field is never migrated.
          '';
        };

        ensureDocumentTypes = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = ''
            Document-type names ensured to exist (created when missing).
            Create-only. paperless-gpt can only classify into an EXISTING
            type, so the extraction vocabulary starts here.
          '';
        };

        enforceTagMatchingNone = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = ''
            Tag names forced to matching_algorithm = NONE (0) whenever their
            live value differs. Machine/lifecycle tags must never feed the
            classifier's auto-matching (the 2026-09-06 empty-vocabulary
            incident); enforcement also heals a restore that brings legacy
            AUTO values back.
          '';
        };

        workflows = lib.mkOption {
          type = lib.types.listOf (
            lib.types.submodule {
              options = {
                name = lib.mkOption {
                  type = lib.types.str;
                  description = "Workflow name; unique among the declared workflows (the create-only key).";
                };
                order = lib.mkOption {
                  type = lib.types.ints.positive;
                  default = 1;
                  description = "Run order among the workflows (paperless's default 1; lower runs first).";
                };
                enabled = lib.mkOption {
                  type = lib.types.bool;
                  default = true;
                  description = ''
                    Whether the workflow is created enabled. Create-only: the
                    switch of an existing workflow is never written again, so
                    a disable made in the UI during an incident sticks across
                    every deploy (the 2026-10-19 Queue Bills lesson).
                  '';
                };
                triggers = lib.mkOption {
                  type = lib.types.listOf (
                    lib.types.enum [
                      "consumption"
                      "document-added"
                      "document-updated"
                      "manual"
                    ]
                  );
                  default = [ "document-added" ];
                  description = ''
                    When the workflow runs: consumption started (1), document
                    added (2, after consumption when the text exists),
                    document updated (3) or manual (5). Sources stay at
                    paperless's default (consume folder, API upload, mail
                    fetch).
                  '';
                };
                actions = lib.mkOption {
                  type = lib.types.listOf (
                    lib.types.submodule {
                      options = {
                        fields = lib.mkOption {
                          type = lib.types.listOf (
                            lib.types.enum [
                              "title"
                              "tags"
                              "correspondent"
                              "document_type"
                              "storage_path"
                              "created"
                            ]
                          );
                          default = [
                            "title"
                            "tags"
                            "correspondent"
                          ];
                          description = ''
                            The suggestion fields one "Apply AI suggestions"
                            action applies. Every action is one classification
                            round of the LLM; two actions with disjoint fields
                            give title/tags and correspondent their own
                            create-missing and overwrite switches.
                          '';
                        };
                        createMissing = lib.mkOption {
                          type = lib.types.bool;
                          default = false;
                          description = ''
                            Create tags, correspondents, document types or
                            storage paths the suggestion names and that do not
                            exist yet.
                          '';
                        };
                        overwriteExisting = lib.mkOption {
                          type = lib.types.bool;
                          default = false;
                          description = ''
                            Overwrite a value the document already carries.
                            A document added by consumption always carries a
                            title (its file name), so a title suggestion only
                            lands with this on; tags are added either way.
                          '';
                        };
                      };
                    }
                  );
                  default = [ ];
                  description = "The workflow's actions; each one an Apply AI suggestions round.";
                };
              };
            }
          );
          default = [ ];
          description = ''
            Workflows ensured to exist through the REST API by the
            paperless-dashboard-provision oneshot, in the store path the
            first switch restarts it on. Create-only by name: an existing
            workflow of that name is never modified, so a change here lands
            only for a workflow that is not there yet (rename it, or remove
            it in the UI first).
          '';
        };
      };

      # Incident-remediation surface (2026-10-19 Wave-6: the hot-db flip left
      # the paperless database schema-empty while every co-tenant stayed
      # healthy). Opt-in by design: a schema-check guard refuses to touch any
      # DB that still has its tables, so the unit can stay declared for a
      # window and be dropped again once the restore is verified.
      options.services.paperless-db-restore = {
        enable = lib.mkEnableOption "one-shot paperless DB restore from a pg_dump custom archive (marker + schema guarded)";

        dumpFile = lib.mkOption {
          type = lib.types.str;
          description = ''
            pg_dump custom-format archive to restore when (and only when) the
            paperless schema is missing. Must be readable by the postgres
            user. A plain string, not a path: absolute host paths are pure-eval
            forbidden in flake checks.
          '';
        };
      };

      config = lib.mkMerge [
        {
          assertions = [
            {
              assertion = !dcfg.enable || cfg.enable;
              message = "services.paperless-dashboard.enable requires services.paperless.enable = true";
            }
            {
              # paperless-ngx reads every Office and e-mail file through the
              # multipart route /tika/form/text of tika-client 1.0.0. Tika 4.x
              # (nixpkgs' default) answers 404 there, so from 2026-12-31 every
              # such consume failed its task while every unit read active. The
              # paired server is the 3.x release paperless-ngx's own compose
              # files name (pkgs/tika-server-standard.nix).
              assertion =
                !cfg.enable
                || (
                  lib.versionAtLeast (tikaPackage.version or "") "3"
                  && lib.versionOlder (tikaPackage.version or "") "4"
                );
              message = ''
                services.paperless: services.tika.package is Tika ${tikaPackage.version or "(no version)"}.
                paperless-ngx ${cfg.package.version} reads each Office and e-mail file through the multipart
                routes of the 3.x server (POST /tika/form/text), which Tika 4 answers with 404. Keep the
                pairing of pkgs/tika-server-standard.nix, or move paperless-ngx to a release whose client
                suits Tika 4; checks.x86_64-linux.paperless-tika-routes proves the routes on the paired server.
              '';
            }
            {
              # The second half of the Office and e-mail consume is the archive
              # rendition: paperless-ngx sends Gotenberg the form field `pdfa`
              # whenever the output type is pdfa, and Gotenberg 9 refuses it
              # ("form field 'pdfa' is unknown to this route; Gotenberg 9 renamed
              # it 'nativePdfA'", HTTP 400). From the lock wave of 2026-12-31 every
              # such consume failed there, on 2027-01-02 again behind a Tika that
              # answered. paperless-ngx does not support Gotenberg 9
              # (paperless-ngx#14839); `pdf` sends no such field.
              assertion =
                !cfg.enable
                || !cfg.configureTika
                || lib.versionOlder (gotenbergPackage.version or "9") "9"
                || (cfg.settings.PAPERLESS_OCR_OUTPUT_TYPE or "pdfa") == "pdf";
              message = ''
                services.paperless: Gotenberg ${gotenbergPackage.version or "(no version)"} refuses the form field `pdfa` that
                paperless-ngx ${cfg.package.version} sends for PAPERLESS_OCR_OUTPUT_TYPE=pdfa (renamed nativePdfA in
                Gotenberg 9; paperless-ngx does not support Gotenberg 9, paperless-ngx#14839): every Office and
                e-mail consume fails at its archive rendition. Keep
                services.paperless.settings.PAPERLESS_OCR_OUTPUT_TYPE = "pdf", or move paperless-ngx to a release
                that supports Gotenberg 9 (that day this pin is lifted). The database-stored application
                configuration (API /api/config/, output_type) overrides the setting when it is not null.
              '';
            }
            {
              assertion =
                (builtins.length dcfg.savedViews)
                == (builtins.length (lib.unique (map (v: v.name) dcfg.savedViews)));
              message = "services.paperless-dashboard.savedViews: duplicate view names are not allowed (create-only convergence keys on the name)";
            }
            {
              # Drift guard: the `groups` role mapping is only meaningful if
              # the group it keys on is actually declared in Pocket ID. Rename
              # oidcAdminGroup (or drop provision.userGroups) and this fails
              # eval instead of silently demoting every SSO login (the mapping
              # is fail-closed).
              assertion =
                !(oidcEnabled && oidcProvisionEnabled)
                || !(options ? services.pocket-id-config)
                || builtins.any (g: g.name == oidcAdminGroup) config.services.pocket-id-config.provision.userGroups;
              message = "services.paperless: OIDC superuser/staff group '${oidcAdminGroup}' is not declared in services.pocket-id-config.provision.userGroups";
            }
            {
              assertion =
                !cfg.enable
                || cfg.llmUpstream != "llama-chat"
                || !(options ? services.llama-chat)
                || config.services.llama-chat.enable;
              message = "services.paperless.llmUpstream = \"llama-chat\" needs services.llama-chat.enable = true: every native AI suggestion would call a port nothing serves";
            }
            {
              assertion =
                !cfg.enable
                || cfg.llmUpstream != "fastflowlm"
                || !(options ? services.fastflowlm)
                || config.services.fastflowlm.enable;
              message = "services.paperless.llmUpstream = \"fastflowlm\" needs services.fastflowlm.enable = true: every native AI suggestion would call a port nothing serves";
            }
            {
              assertion =
                (builtins.length dcfg.workflows)
                == (builtins.length (lib.unique (map (wf: wf.name) dcfg.workflows)));
              message = "services.paperless-dashboard.workflows: duplicate workflow names are not allowed (create-only convergence keys on the name)";
            }
            {
              # The rule of paperless's WorkflowSerializer: suggestions are made
              # from the document content, which does not exist until after
              # consumption has finished, so the API refuses a workflow whose
              # only trigger is consumption started. Refused at eval instead
              # of by a failed provisioner run.
              assertion = builtins.all (
                wf: wf.actions == [ ] || builtins.any (t: t != "consumption") wf.triggers
              ) dcfg.workflows;
              message = "services.paperless-dashboard.workflows: an Apply AI suggestions action needs a trigger other than consumption (document-added, document-updated or manual)";
            }
          ];
        }

        (lib.mkIf cfg.enable {
          services.paperless = {
            port = ports.paperless;
            address = "127.0.0.1";

            # All state (db, search index, media, consume dir, trash, exporter
            # output) lives on the dedicated pool subvol so it is independently
            # snapshottable via the btrbk-pool instance and survives an NVMe
            # loss. mkDefault: VM tests override this to a local path.
            dataDir = lib.mkDefault "/mnt/pool/services/paperless";

            # Sets PAPERLESS_URL only (correct CSRF/absolute URLs behind the
            # proxy). configureNginx stays off — Caddy is the house proxy and
            # exposure goes through the standard Layer-2 protectedVHost.
            domain = "paperless.${config.networking.domain}";

            # sops secret; consumed by paperless-scheduler via systemd
            # LoadCredential (read by PID 1, root ownership is sufficient).
            # Re-set on every scheduler start only when the value changed
            # (upstream manage_superuser + superuser-state guard).
            passwordFile = config.sops.secrets.paperless_admin_password.path;

            # Shared PostgreSQL instance (Immich runs on it too). Peer auth via
            # /run/postgresql — no password secret needed. The module adds
            # ensureDatabases/ensureUsers and orders every unit after
            # postgresql.target.
            database.createLocally = true;

            # Office + e-mail parsing. Wires PAPERLESS_TIKA_* endpoints and runs
            # tika (Java, OCR-enabled) + gotenberg (LibreOffice/Chromium
            # conversions) as additional units — see systemd.services below.
            configureTika = true;

            # Daily documentexporter -> dataDir/export; freshness is watched by
            # services.backup-coordination (see configuration.nix). The exporter
            # output is the primary DR artifact (restorable into any fresh
            # paperless via document_importer).
            exporter.enable = true;

            settings = {
              # Loopback host allowlist (v3.5 semantics change, hit live
              # 2026-11-20 with the nixpkgs float): PAPERLESS_URL being set
              # flips ALLOWED_HOSTS from ["*"] to [localhost + the URL's
              # hostname] — and Django treats 127.0.0.1 as a DIFFERENT Host
              # than localhost, so every loopback consumer (paperless-gpt's
              # pre-start probe, triage/exporter API calls — Host:
              # 127.0.0.1:2892) got DisallowedHost-400s and the gpt unit
              # crash-looped 45 restarts post-deploy. Upstream appends only
              # "localhost" (its Docker health check); 127.0.0.1 is the same
              # trusted loopback class. The PAPERLESS_URL hostname
              # (paperless.home.lan) is appended separately by upstream and
              # remains the only routable host.
              PAPERLESS_ALLOWED_HOSTS = "127.0.0.1,localhost";

              # Rebuilds tesseract with equ+osd plus every language named here
              # (the nixpkgs module splits this on "+" and feeds it to
              # tesseract5.override.enableLanguages).
              # pol added 2026-10-29: this archive is Polish-heavy (Alior/
              # mBank/Credit Agricole statements, "Faktura VAT" invoices,
              # Polish correspondence) and deu+eng silently drops every
              # diacritic, so search and LLM extraction ran on mangled text.
              PAPERLESS_OCR_LANGUAGE = "deu+eng+pol";

              # Plain PDF renditions of Office and e-mail files: Gotenberg 9
              # refuses the `pdfa` form field paperless-ngx sends under its
              # default output type (see the assertion above). The original
              # stays the archive's source of truth; only the rendition changes.
              # A value stored in the application configuration of the instance
              # (Settings in the web UI, API /api/config/) overrides this.
              PAPERLESS_OCR_OUTPUT_TYPE = "pdf";

              # v3 defaults already sane: OCR_MODE=auto (OCR only when the
              # original has no text layer), ARCHIVE_FILE_GENERATION=auto,
              # OCR_DESKEW/ROTATE_PAGES=true, DATE_ORDER=DMY, audit log on,
              # tantivy index managed by the module.

              # Archive layout: year/correspondent/title; empty segments are
              # dropped rather than rendered as "none". v3 native Jinja-style
              # double-curly placeholders (single-curly still works but logs a
              # deprecation warning on every start).
              PAPERLESS_FILENAME_FORMAT = "{{ created_year }}/{{ correspondent }}/{{ title }}";
              PAPERLESS_FILENAME_FORMAT_REMOVE_NONE = true;

              # Deletions park in the trash dir for 30 days (default delay)
              # before the nightly empty-trash task purges them.
              PAPERLESS_TRASH_DIR = "${dataDir}/trash";

              # No phone-home version checks — updates arrive via nixpkgs.
              PAPERLESS_ENABLE_UPDATE_CHECK = false;

              # Two celery workers (default 1): OCR + AI classification of
              # multi-document batches parallelizes; 16-core host, 2G ceiling.
              PAPERLESS_TASK_WORKERS = 2;

              # Consume subdirectories too (folder drops from a scanner's
              # document feeder)…
              PAPERLESS_CONSUMER_RECURSIVE = true;
              # …and split multi-document scans on PATCHT barcodes, plus accept
              # Code-39 ASN barcodes to assign archive serial numbers.
              PAPERLESS_CONSUMER_ENABLE_BARCODES = true;
              PAPERLESS_CONSUMER_ENABLE_ASN_BARCODE = true;

              # Reject duplicate content at the door (delete the incoming file,
              # fail the task with document_already_exists). Paperless's DEFAULT
              # only WARNS and stores the duplicate — proven live 2026-09-03:
              # the same bank statement mailed to two mailboxes arrived via
              # InboxClean's per-account ledgers within seconds and Paperless
              # archived every byte-identical copy ("Consuming duplicate … 1
              # existing document(s) share the same content", then succeeded
              # anyway). InboxClean's fire-and-forget upload still records its
              # ledger entry, so a rejected duplicate never re-uploads.
              PAPERLESS_CONSUMER_DELETE_DUPLICATES = true;

              # --- Paperless AI (v3) on the local LLM ------------------------
              # Backend "openai-like" against services.paperless.llmUpstream:
              # llama-chat by default (through ai-meter when it is on; the
              # minted key then arrives through the EnvironmentFile below and
              # replaces this dummy). llama-server and FastFlowLM ignore the
              # Authorization header, so a dummy satisfies llama-index's
              # "key required" guard without a sops secret.
              # LLM_ALLOW_INTERNAL_ENDPOINTS defaults to true (localhost
              # endpoints allowed).
              PAPERLESS_AI_ENABLED = true;
              PAPERLESS_AI_LLM_BACKEND = "openai-like";
              PAPERLESS_AI_LLM_ENDPOINT = llmEndpoint;
              PAPERLESS_AI_LLM_MODEL = llmModel;
              PAPERLESS_AI_LLM_API_KEY = "local-llm-no-auth";
              # The brain loads on demand: 111-202 s to /health for the Qwen4
              # cold load in the unit-shaped sandbox, far longer inside an IO
              # storm, and the default 120s timeout would abort the first AI
              # request of an idle period. 480 s was FastFlowLM's cold-load
              # budget and covers llama-chat's the same way.
              PAPERLESS_AI_LLM_REQUEST_TIMEOUT = 480;
              # Pin suggestion output to German — the archive's majority
              # language (DE docs/receipts + PL statements + EN manuals).
              # Unset, paperless falls back to the per-user UI display
              # language, which makes titles/tags drift with account
              # settings. Revisit if the Stage-0 eval (execution plan A3)
              # shows per-document language matters more than consistency.
              PAPERLESS_AI_LLM_OUTPUT_LANGUAGE = "German";
              # LLM index (RAG vector store) daily rebuild. Upstream default
              # 10 2 * * * sits inside the 02:00 backup cluster (db-backup
              # 02:00+jitter, share-link cleanup 02:00); 03:30 keeps the
              # nightly IO burst staggered after the exporter (01:30). This
              # is a 3.2.x setting — inert-but-harmless on 3.1.x, live once
              # the locked nixpkgs 3.2.1 rides in on the next deploy.
              PAPERLESS_LLM_INDEX_TASK_CRON = "30 3 * * *";
              # --- Embeddings (RAG semantic search) on llama-server (GPU) -------
              # Served by the llama-rag module's embeddings instance (bge-m3)
              # at :8848. llama-server is OpenAI-compatible and ignores the
              # Authorization header, so a dummy API key satisfies llama-index's
              # "key required" guard. The embedding model alias is set via
              # --alias on the llama-server side (see llama-rag.nix).
              PAPERLESS_AI_LLM_EMBEDDING_BACKEND = "openai-like";
              PAPERLESS_AI_LLM_EMBEDDING_ENDPOINT = embeddingEndpoint;
              PAPERLESS_AI_LLM_EMBEDDING_MODEL = config.services.llama-rag.embeddingsAlias;
              PAPERLESS_AI_LLM_EMBEDDING_API_KEY = "llama-server-no-auth";
              # Precedence is DB > env (paperless config.py: `app_config.x or
              # settings.X`), so a UI save in Application Configuration would
              # silently override these. No PAPERLESS_AI_LLM_RERANKER_* exists
              # in paperless 3.1.3 (zero rerank support upstream) — do not
              # attempt to wire the :8849 reranker from env vars.
            }
            # --- Outbound email via the central mail relay ----------------------
            # Point Django's SMTP backend at the loopback relay (no auth, no
            # TLS — the relay is loopback-only and the relay→upstream leg is
            # where credentials/TLS live). EMAIL_ENABLED flips on precisely
            # because the host is no longer the literal string "localhost"
            # (paperless settings.py: EMAIL_HOST != "localhost" or user != "").
            # DEFAULT_FROM_EMAIL = PAPERLESS_EMAIL_FROM; it MUST be on a domain
            # the upstream provider verified — locally-generated senders are
            # rewritten by the relay, but this explicit value is what every
            # sent mail carries.
            // lib.optionalAttrs mailRelayEnabled {
              PAPERLESS_EMAIL_HOST = "127.0.0.1";
              PAPERLESS_EMAIL_PORT = ports.mail-relay;
              PAPERLESS_EMAIL_HOST_USER = "";
              PAPERLESS_EMAIL_HOST_PASSWORD = "";
              PAPERLESS_EMAIL_USE_TLS = false;
              PAPERLESS_EMAIL_USE_SSL = false;
              PAPERLESS_EMAIL_FROM = config.services.mail-relay.fromAddress;
            }
            # --- Layer 1 SSO: native OIDC via Pocket ID ------------------------
            # The provider JSON (with the client secret) rides in the
            # paperless-oidc-setup env file, never in the store. AUTO_SIGNUP:
            # the first Pocket ID login provisions the paperless user.
            // lib.optionalAttrs oidcEnabled {
              PAPERLESS_APPS = "allauth.socialaccount.providers.openid_connect";
              PAPERLESS_SOCIAL_AUTO_SIGNUP = true;
              # Map the Pocket ID `groups` claim to Django roles on every
              # login: members of oidcAdminGroup become superuser + staff.
              # FAIL CLOSED — a missing/empty claim DEMOTES (signals.py sets
              # is_superuser = group in claim), so a broken IdP never leaves
              # stale privilege behind. The claim only exists when the
              # `groups` scope is requested (see SCOPE above).
              PAPERLESS_SOCIAL_ACCOUNT_SYNC_GROUPS_CLAIM = "groups";
              PAPERLESS_SOCIAL_ACCOUNT_SYNC_SUPERUSER_GROUP = oidcAdminGroup;
              PAPERLESS_SOCIAL_ACCOUNT_SYNC_STAFF_GROUP = oidcAdminGroup;
            };
          };

          # The Tika paired with paperless-ngx (the assertion above says why it
          # is the 3.x server and not nixpkgs' default).
          services.tika.package = pkgs.callPackage ../../../pkgs/tika-server-standard.nix { };
          services.tika.port = ports.tika;
          services.gotenberg.port = ports.gotenberg;

          systemd.tmpfiles.settings."20-paperless-trash" = {
            "${dataDir}/trash".d = {
              inherit (cfg) user;
              group = config.users.users.${cfg.user}.group;
            };
          };

          # nixpkgs ships the exporter timer WITHOUT Persistent=true — the only
          # backup timer in the fleet that misses boot catch-up. Proven live
          # 2026-08-31: with the machine off at the 01:30 window during the DAS
          # outage, the export stayed 254h stale after recovery while every
          # Persistent backup timer re-fired at the 14:30 boot. Missed windows
          # now fire as soon as the timer unit comes back.
          systemd.timers.paperless-exporter.timerConfig.Persistent = true;

          systemd.services =
            let
              mountGate = aiMeterUnitFragment // {
                unitConfig.RequiresMountsFor = [ dataDir ];
                inherit onFailure;
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
              };
            in
            {
              # Upstream defaultServiceConfig already hardens thoroughly (strict
              # ProtectSystem, empty CapabilityBoundingSet, SystemCallFilter). Only
              # resource ceilings + I/O tier are layered on top.
              paperless-web = mountGate // {
                serviceConfig = lib.mkMerge [
                  ioTier.background
                  {
                    MemoryMax = "2G";
                    CPUQuota = "200%";
                  }
                  oidcEnvFragment
                  aiMeterEnvFragment
                ];
              };
              # Scheduler runs DB migrations + superuser bootstrap in preStart;
              # give the first start (migration + index init) headroom over the
              # global 3min DefaultTimeoutStartSec.
              paperless-scheduler = mountGate // {
                serviceConfig = lib.mkMerge [
                  ioTier.background
                  {
                    MemoryMax = "512M";
                    CPUQuota = "100%";
                    TimeoutStartSec = "5min";
                  }
                  oidcEnvFragment
                  aiMeterEnvFragment
                ];
              };
              # Task queue does OCR + classification + AI indexing — the heavyweight.
              paperless-task-queue = mountGate // {
                serviceConfig = lib.mkMerge [
                  ioTier.background
                  {
                    MemoryMax = "2G";
                    CPUQuota = "200%";
                  }
                  oidcEnvFragment
                  aiMeterEnvFragment
                ];
              };
              paperless-consumer = mountGate // {
                serviceConfig = lib.mkMerge [
                  ioTier.background
                  {
                    MemoryMax = "1G";
                    CPUQuota = "200%";
                  }
                  oidcEnvFragment
                  aiMeterEnvFragment
                  {
                    # Group-writable consume dir: interactive scan drops (lars
                    # is in the paperless group) land as lars-owned files the
                    # paperless user can still read+unlink for ingest. MUST run
                    # as root — the "+" ExecStartPre prefix — because the
                    # sandboxed paperless-user preStart gets EPERM on this
                    # chmod, which start-limit-killed the consumer for 30 min
                    # (live 2026-10-19 04:37, boot journal). Existence-guarded:
                    # on a very first boot the upstream preStart mkdir may not
                    # have run yet; perms then apply on the next consumer
                    # restart instead of failing the unit. Deliberately a unit
                    # hook, not tmpfiles: tmpfiles can fire before the pool
                    # mount and create the path on the root-fs mountpoint
                    # instead.
                    ExecStartPre = [
                      "+${pkgs.runtimeShell} -c 'if [ -d ${dataDir}/consume ]; then chmod 2775 ${dataDir}/consume; fi'"
                    ];
                  }
                ];
              };

              # One-time SQLite → PostgreSQL engine migration (2026-08-18 switch
              # to database.createLocally). The nixpkgs scheduler preStart gates
              # BOTH `manage.py migrate` and `manage_superuser` on state files in
              # dataDir that survive the engine switch: src-version (same package
              # version ⇒ migrate SKIPPED ⇒ the fresh postgres DB never gets its
              # tables) and superuser-state (admin bootstrap SKIPPED ⇒ no login).
              # Live incident 2026-08-18: scheduler crash-looped with
              # `UndefinedTable: relation "auth_user" does not exist` and dragged
              # web/consumer/task-queue down as dependencies. Drop BOTH files
              # while the legacy db.sqlite3 is still present so the bootstrap
              # re-runs once against postgres. Self-neutralizing: removing
              # db.sqlite3 after verification makes the Condition skip forever;
              # re-running while it exists is harmless (migrate is idempotent,
              # manage_superuser no-ops once the admin exists, preStart rewrites
              # the state files).
              paperless-sqlite-to-pg-migration = {
                description = "Paperless SQLite-to-PostgreSQL migration bootstrap";
                unitConfig.ConditionPathExists = [ "${dataDir}/db.sqlite3" ];
                before = [ "paperless-scheduler.service" ];
                wantedBy = [ "paperless-scheduler.service" ];
                serviceConfig.Type = "oneshot";
                # Stay "active (exited)" after the first run: wantedBy points
                # at paperless-scheduler (not a target), so every scheduler
                # restart re-pulls this unit — without RemainAfterExit each
                # pull re-runs the script and the activation-window churn
                # burned the start limit (start-limit-hit exit-4 at the
                # 2026-10-03 switch). The script is only ever needed once
                # per boot while db.sqlite3 still exists.
                serviceConfig.RemainAfterExit = true;
                script = "rm -f '${dataDir}/superuser-state' '${dataDir}/src-version'";
              };

              # Wave-6 remediation (2026-10-19): the hot-db flip mounted the
              # new cluster with the paperless database schema-empty. Runs
              # BEFORE any paperless unit (before/wantedBy all four), and only
              # ever acts when the config table is genuinely absent AND the
              # marker is missing — a healthy DB is never clobbered. Drop
              # services.paperless-db-restore.enable from configuration.nix
              # after the restore is verified live.
              paperless-db-restore = lib.mkIf rcfg.enable {
                description = "Paperless DB restore from pg_dump (Wave-6 incident, one-shot, guarded)";
                unitConfig.ConditionPathExists = [ rcfg.dumpFile ];
                before = paperlessUnits;
                wantedBy = paperlessUnits;
                after = [ "postgresql.service" ];
                wants = [ "postgresql.service" ];
                path = [
                  config.services.postgresql.package
                  pkgs.util-linux
                  pkgs.coreutils
                  config.systemd.package
                ];
                serviceConfig = {
                  Type = "oneshot";
                  # Same re-pull lesson as the migration unit above.
                  RemainAfterExit = true;
                  User = "root";
                  StateDirectory = "paperless-db-restore";
                  TimeoutStartSec = "10min";
                };
                script = ''
                  set -euo pipefail
                  marker=/var/lib/paperless-db-restore/restored.done
                  dump='${rcfg.dumpFile}'
                  if [ -e "$marker" ]; then
                    echo "paperless-db-restore: marker present - restore already done, no-op"
                    exit 0
                  fi
                  # Schema check: refuse to touch any DB that still has its
                  # tables (fresh install mid-migration included — that is
                  # exactly the state this unit must NOT clobber).
                  schema=$(runuser -u postgres -- psql -d paperless -Atc \
                    "select 1 from information_schema.tables where table_schema='public' and table_name='paperless_applicationconfiguration' limit 1" || true)
                  if [ -n "$schema" ]; then
                    echo "paperless-db-restore: schema present - DB not empty, nothing to restore (drop the enable flag)"
                    exit 0
                  fi
                  # Dump sanity: non-empty AND a readable custom-format
                  # archive, BEFORE dropping anything.
                  [ -s "$dump" ]
                  runuser -u postgres -- pg_restore --list "$dump" > /dev/null
                  echo "paperless-db-restore: schema missing + dump verified - restoring"
                  systemctl stop paperless-web.service paperless-scheduler.service paperless-task-queue.service paperless-consumer.service || true
                  runuser -u postgres -- dropdb --if-exists paperless
                  runuser -u postgres -- createdb -O paperless paperless
                  runuser -u postgres -- pg_restore --dbname=paperless --no-owner "$dump"
                  systemctl start paperless-consumer.service paperless-scheduler.service paperless-task-queue.service paperless-web.service
                  touch "$marker"
                  echo "paperless-db-restore: restore complete, marker written"
                '';
              };

              # Tika (Java + tesseract subprocess for OCR'd attachments) and
              # Gotenberg (spawns LibreOffice + Chromium on demand) come from
              # their nixpkgs modules with their own sandboxing; layer the house
              # resource ceilings, I/O tier, and rate limits on top. Without
              # these, an Office-heavy consume batch would run at default
              # (unbounded) priority against the QLC NVMe.
              tika = {
                inherit onFailure;
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
                serviceConfig = lib.mkMerge [
                  ioTier.background
                  {
                    MemoryMax = "2G";
                    CPUQuota = "200%";
                  }
                ];
              };
              gotenberg = {
                inherit onFailure;
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
                # Gotenberg 8.36 ships an always-on OTel autoexport metrics
                # uploader whose compiled-in default endpoint is
                # https://localhost:4318 — a TLS error against our plaintext
                # collector every 60s (live 2026-08-18). Gotenberg's autoexport
                # path parses the endpoint as a URL, so unlike code-configured
                # Go otlptracehttp (bare host:port) it REQUIRES the scheme:
                # schemeless "localhost:4318" parses as scheme "localhost" and
                # posts to https:///v1/metrics ("no Host in request URL").
                # http:// explicitly selects the plaintext OTLP/HTTP receiver.
                environment.OTEL_EXPORTER_OTLP_ENDPOINT = "http://localhost:${toString ports.signoz-otlp-http}";
                serviceConfig = lib.mkMerge [
                  ioTier.background
                  {
                    MemoryMax = "2G";
                    CPUQuota = "200%";
                  }
                ];
              };
            }
            # Bridges the Pocket ID client secret into the OIDC env file read by
            # all four paperless units (LoadCredential = PID 1 reads the file as
            # root, crossing pocket-id's 0700-ish dataDir). A missing secret is
            # FATAL for LoadCredential (systemd.exec: with a path given, absence
            # is an error — no optional prefix exists), so ConditionPathExists
            # gates the whole unit: before pocket-id-provision has created the
            # client, the bridge skips cleanly (inactive, NOT failed) and the
            # units' optional (-) env file makes paperless boot
            # local-login-only instead of failing. Indirect unit (wantedBy =
            # paperless-*) — deploy.sh restarts it in the dedicated OIDC-bridge
            # block (the provisioner loop's is-enabled gate skips indirect
            # units, the dnsblockd 2026-08-22 lesson).
            // lib.optionalAttrs oidcEnabled {
              paperless-oidc-setup = {
                description = "Paperless — Pocket ID OIDC secret bridge";
                after = [ "pocket-id-provision.service" ];
                wants = [ "pocket-id-provision.service" ];
                before = paperlessUnits;
                wantedBy = paperlessUnits;
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
                unitConfig.ConditionPathExists = [
                  "${pocketIdDataDir}/client-secrets/paperless"
                ];

                serviceConfig = lib.mkMerge [
                  {
                    Type = "oneshot";
                    RemainAfterExit = true;
                    StateDirectory = "paperless-oidc";
                    LoadCredential = [
                      "pocket-id-secret:${pocketIdDataDir}/client-secrets/paperless"
                    ];
                  }
                  (harden { ProtectSystem = "strict"; })
                  (serviceOneshotDefaults { })
                ];

                path = [
                  pkgs.coreutils
                  pkgs.jq
                ];

                script = ''
                  secret_file="''${CREDENTIALS_DIRECTORY}/pocket-id-secret"
                  umask 077

                  # Defense-in-depth: the ConditionPathExists gate should make
                  # this unreachable, but never hard-fail the stack on a race —
                  # an empty-providers value keeps Django parsing.
                  if [ ! -s "$secret_file" ]; then
                    printf 'PAPERLESS_SOCIALACCOUNT_PROVIDERS={}\n' > "${oidcEnvFile}"
                    echo "paperless-oidc-setup: Pocket ID secret missing — paperless starts local-login-only (check pocket-id-provision)"
                    exit 0
                  fi

                  # jq -c keeps the JSON on ONE line (multi-line values are not
                  # valid in systemd EnvironmentFiles); --arg is injection-safe
                  # against quotes inside the secret.
                  printf 'PAPERLESS_SOCIALACCOUNT_PROVIDERS=%s\n' "$(
                    jq -c --arg secret "$(cat "$secret_file")" \
                      '.openid_connect.APPS[0].secret = $secret' \
                      ${oidcProvidersJson}
                  )" > "${oidcEnvFile}"
                  # Password login is DISABLED only while the Pocket ID secret
                  # is present (user decision 2026-09-02: "I do not like
                  # password logins"): the flags ride in the SAME env file, so
                  # a degraded bridge (secret missing → condition-skip → file
                  # absent → optional "-" prefix) AUTOMATICALLY restores the
                  # password form as break-glass. SSO fully on or fully off —
                  # never a locked-out middle state where neither path answers.
                  # Caveat: DISABLE_REGULAR_LOGIN also blocks username/password
                  # API-token acquisition (mobile app password login); existing
                  # API tokens keep working.
                  printf 'PAPERLESS_DISABLE_REGULAR_LOGIN=true\n' >> "${oidcEnvFile}"
                  printf 'PAPERLESS_REDIRECT_LOGIN_TO_SSO=true\n' >> "${oidcEnvFile}"
                  echo "paperless-oidc-setup: Pocket ID OIDC env file written (password login disabled, redirect-to-SSO on)"
                '';
              };
            }

            # ── Declarative dashboards: saved-view provisioner ──────────────────
            # Drives the REST API with a runtime-minted DRF token. Visibility
            # rides the API v9 LEGACY fields (Accept: application/json;
            # version=9): SavedViewSerializer.create() merges them ADDITIVELY
            # into UiSettings.saved_views.dashboard_views_visible_ids — the
            # only non-destructive path. The v10 ui_settings POST is a
            # WHOLESALE settings replacement (dark mode, language, everything)
            # and is never used for writes here, only read for verification.
            # Create-only convergence: same-name views are skipped forever, so
            # the user's manual reordering/edits always win. Indirect unit
            # (wantedBy = paperless-web) — converged per-deploy by the
            # dedicated deploy.sh block (the provisioner loop's is-enabled
            # gate skips indirect units, the dnsblockd 2026-08-22 lesson).
            # Deliberately no restartTriggers: they are inert on
            # oneshot+RemainAfterExit (dead config per deploy-restart-audit);
            # a spec change rewrites the unit file via viewsJson, and stc
            # restarts units whose FILE changed.
            // lib.optionalAttrs dcfg.enable {
              paperless-dashboard-provision = {
                description = "Paperless - declarative saved views, entities and workflows provisioner";
                after = [ "paperless-web.service" ];
                wants = [ "paperless-web.service" ];
                wantedBy = [ "paperless-web.service" ];
                # ReadWritePaths below targets the pool-backed dataDir —
                # mount-gated like every upstream paperless-* unit.
                unitConfig.RequiresMountsFor = [ cfg.dataDir ];
                inherit onFailure;
                startLimitBurst = 5;
                startLimitIntervalSec = 300;

                serviceConfig = lib.mkMerge [
                  {
                    Type = "oneshot";
                    RemainAfterExit = true;
                    # paperless OS user: paperless-manage + drf_create_token
                    # need the peer-auth PostgreSQL socket identity.
                    User = cfg.user;
                    StateDirectory = "paperless-dashboard";
                    StateDirectoryMode = "0700";
                    TimeoutStartSec = "3min";
                    # EVERY paperless-manage invocation runs Django system
                    # checks, and paperless-ngx's checks.py writes a
                    # __paperless_write_test_<pid>__ probe into the dataDir
                    # (paperless-ngx 3.1.3 src/paperless/checks.py:33).
                    # Without write access the first manage call dies EROFS —
                    # the 2026-09-16 failure where BOTH the owner-resolver
                    # and the drf_create_token mint crashed. Mirror the
                    # upstream paperless-* units' ReadWritePaths.
                    ReadWritePaths = [ cfg.dataDir ];
                  }
                  (harden { ProtectSystem = "strict"; })
                  (serviceOneshotDefaults { })
                ];

                path = [
                  pkgs.coreutils
                  pkgs.curl
                  pkgs.gnugrep
                  pkgs.jq
                ];

                # paperless-web is Type=simple: "active" before Django binds
                # its port — poll the login page before touching the API.
                preStart = ''
                  curl -sf --retry 30 --retry-delay 2 --retry-all-errors \
                    -o /dev/null http://127.0.0.1:${toString cfg.port}/accounts/login/
                '';

                script = ''
                  API_BASE="http://127.0.0.1:${toString cfg.port}"
                  MANAGE="${cfg.manage}/bin/paperless-manage"

                  api() {
                    # api METHOD PATH [JSON_BODY] -> response JSON on stdout.
                    # On HTTP failure the body is dumped to stderr (journal)
                    # before returning non-zero.
                    local out status body
                    if [ $# -ge 3 ]; then
                      out=$(curl -s -w '\n%{http_code}' -X "$1" \
                        --header @"$TOKEN_FILE" \
                        -H 'Accept: application/json; version=9' \
                        -H 'Content-Type: application/json' \
                        -d "$3" "$API_BASE$2") || return 1
                    else
                      out=$(curl -s -w '\n%{http_code}' \
                        --header @"$TOKEN_FILE" \
                        -H 'Accept: application/json; version=9' \
                        "$API_BASE$2") || return 1
                    fi
                    status="''${out##*$'\n'}"
                    body="''${out%$'\n'*}"
                    if [ "$status" -ge 200 ] 2>/dev/null && [ "$status" -lt 300 ] 2>/dev/null; then
                      printf '%s' "$body"
                    else
                      echo "paperless-dashboard-provision: $1 $2 -> HTTP $status: $(printf '%s' "$body" | head -c 400)" >&2
                      return 1
                    fi
                  }

                  # 1. Owner resolution: config pin > single SocialAccount
                  #    link (the Pocket ID SSO user) > admin fallback.
                  if [ -n "${ownerOpt}" ]; then
                    OWNER="${ownerOpt}"
                    echo "paperless-dashboard-provision: owner pinned by config: $OWNER"
                  else
                    RESOLVED=$("$MANAGE" shell < ${ownerResolverPy} 2>/dev/null || true)
                    case "$RESOLVED" in
                      USER:*)
                        OWNER="''${RESOLVED#USER:}"
                        echo "paperless-dashboard-provision: owner auto-resolved to SSO user: $OWNER"
                        ;;
                      AMBIGUOUS:*)
                        OWNER=admin
                        echo "paperless-dashboard-provision: multiple SocialAccount users (''${RESOLVED#AMBIGUOUS:}) - falling back to admin" >&2
                        ;;
                      *)
                        OWNER=admin
                        echo "paperless-dashboard-provision: no SocialAccount-linked user (or resolver failed) - falling back to admin"
                        ;;
                    esac
                  fi

                  # 2. Idempotent DRF token mint. stdout is
                  #    "Generated token <40-hex> for user <name>" (DRF 3.17.1
                  #    authtoken/management/commands/drf_create_token.py); the
                  #    key is extracted, validated, then the file is rewritten
                  #    as a curl --header @file so the token never appears in
                  #    argv, an env var, or the journal.
                  TOKEN_FILE=$(mktemp "''${STATE_DIRECTORY}/token.XXXXXX")
                  ADMIN_TOKEN_FILE=""
                  trap 'rm -f "$TOKEN_FILE" "$ADMIN_TOKEN_FILE" 2>/dev/null || true' EXIT
                  if ! "$MANAGE" drf_create_token "$OWNER" > "$TOKEN_FILE"; then
                    echo "paperless-dashboard-provision: token mint failed for '$OWNER' (user missing?)" >&2
                    exit 1
                  fi
                  TOKEN=$(grep -oE '[0-9a-f]{40}' "$TOKEN_FILE" | head -n1)
                  if ! printf '%s' "$TOKEN" | grep -qE '^[0-9a-f]{40}$'; then
                    echo "paperless-dashboard-provision: token extraction failed (unexpected drf_create_token output)" >&2
                    exit 1
                  fi
                  printf 'Authorization: Token %s\n' "$TOKEN" > "$TOKEN_FILE"

                  # 2b. Declarative entity ensure (create-only): tags first
                  #     (views resolve tag names AFTER this), then custom
                  #     fields. The 2026-10-27 drift (SUPERB restore wiped
                  #     faktura + gpt lifecycle tags + 2 pilot fields) heals
                  #     here on every provisioner run.
                  TAGS_CREATED=0
                  while IFS= read -r TNAME; do
                    [ -n "$TNAME" ] || continue
                    if ! printf '%s' "$(api GET "/api/tags/?page_size=100000" 2>/dev/null)" \
                      | jq -e --arg n "$TNAME" 'any(.results[]?; .name == $n)' >/dev/null 2>&1; then
                      NEW_TAG=$(api POST /api/tags/ "{\"name\":\"''${TNAME}\"}") \
                        || { echo "paperless-dashboard-provision: tag create failed for '$TNAME'" >&2; exit 1; }
                      echo "paperless-dashboard-provision: ensured tag '$TNAME' (id=$(printf '%s' "$NEW_TAG" | jq -r '.id'))"
                      TAGS_CREATED=$((TAGS_CREATED + 1))
                    fi
                  done <<<"$(jq -r '.[]' ${ensureTagsJson} 2>/dev/null || true)"

                  FIELDS_CREATED=0
                  while IFS= read -r FNAME; do
                    [ -n "$FNAME" ] || continue
                    if ! printf '%s' "$(api GET "/api/custom_fields/?page_size=100000" 2>/dev/null)" \
                      | jq -e --arg n "$FNAME" 'any(.results[]?; .name == $n)' >/dev/null 2>&1; then
                      FTYPE=$(jq -r --arg n "$FNAME" '.[] | select(.name == $n) | .data_type' ${ensureFieldsJson})
                      NEW_FIELD=$(api POST /api/custom_fields/ "{\"name\":\"''${FNAME}\",\"data_type\":\"''${FTYPE}\"}") \
                        || { echo "paperless-dashboard-provision: custom field create failed for '$FNAME'" >&2; exit 1; }
                      echo "paperless-dashboard-provision: ensured custom field '$FNAME' (''${FTYPE}, id=$(printf '%s' "$NEW_FIELD" | jq -r '.id'))"
                      FIELDS_CREATED=$((FIELDS_CREATED + 1))
                    fi
                  done <<<"$(jq -r '.[].name' ${ensureFieldsJson} 2>/dev/null || true)"

                  # 2c. Document types, create-only, same shape as above.
                  #     The type vocabulary is what paperless-gpt's extraction
                  #     prompt chooses from; with only 3 types the classifier
                  #     could not answer for 1,781 untyped documents
                  #     (2026-10-29 audit).
                  DOCTYPES_CREATED=0
                  while IFS= read -r DTNAME; do
                    [ -n "$DTNAME" ] || continue
                    if ! printf '%s' "$(api GET "/api/document_types/?page_size=100000" 2>/dev/null)" \
                      | jq -e --arg n "$DTNAME" 'any(.results[]?; .name == $n)' >/dev/null 2>&1; then
                      NEW_DT=$(api POST /api/document_types/ "{\"name\":\"''${DTNAME}\"}") \
                        || { echo "paperless-dashboard-provision: document type create failed for '$DTNAME'" >&2; exit 1; }
                      echo "paperless-dashboard-provision: ensured document type '$DTNAME' (id=$(printf '%s' "$NEW_DT" | jq -r '.id'))"
                      DOCTYPES_CREATED=$((DOCTYPES_CREATED + 1))
                    fi
                  done <<<"$(jq -r '.[]' ${ensureDocTypesJson} 2>/dev/null || true)"

                  # 2d. Tag matching hygiene (ENFORCED, not create-only):
                  #     machine/lifecycle tags get matching_algorithm=0. An
                  #     AUTO tag that is also the inbox tag makes the hourly
                  #     classifier train on every incoming document, the
                  #     2026-09-06 empty-vocabulary failure class.
                  MATCHING_FIXED=0
                  MATCHING_TAGS_JSON=$(api GET "/api/tags/?page_size=100000")
                  while IFS= read -r MTNAME; do
                    [ -n "$MTNAME" ] || continue
                    MID=$(printf '%s' "$MATCHING_TAGS_JSON" | jq -r --arg n "$MTNAME" \
                      'first(.results[] | select(.name == $n) | .id | tostring) // "MISSING"')
                    if [ "$MID" = "MISSING" ]; then
                      echo "paperless-dashboard-provision: matching-none: tag '$MTNAME' does not exist - skipping" >&2
                      continue
                    fi
                    MALGO=$(printf '%s' "$MATCHING_TAGS_JSON" | jq -r --arg id "$MID" \
                      'first(.results[] | select((.id|tostring) == $id) | .matching_algorithm)')
                    if [ "$MALGO" != "0" ]; then
                      api PATCH "/api/tags/$MID/" '{"matching_algorithm":0,"match":""}' >/dev/null \
                        || { echo "paperless-dashboard-provision: matching-none PATCH failed for '$MTNAME'" >&2; exit 1; }
                      echo "paperless-dashboard-provision: tag '$MTNAME' matching_algorithm $MALGO -> 0 (auto-matching off)"
                      MATCHING_FIXED=$((MATCHING_FIXED + 1))
                    fi
                  done <<<"$(jq -r '.[]' ${matchingNoneJson} 2>/dev/null || true)"

                  # 3. Existing view names (owner-scoped: SavedView is an
                  #    owned object) + the tag name->id map. Tag names are NOT
                  #    unique at the DB level (tree tags); exact-match first
                  #    hit wins, deterministically.
                  EXISTING=$(api GET "/api/saved_views/?page_size=100000" | jq -r '.results[].name')
                  TAGS_JSON=$(api GET "/api/tags/?page_size=100000")

                  tag_id() {
                    printf '%s' "$TAGS_JSON" | jq -r --arg n "$1" \
                      'first(.results[] | select(.name == $n) | .id | tostring) // "MISSING"'
                  }

                  # 4. Create-only loop. A subshell would eat the counters, so
                  #    the name list feeds a here-string instead of a pipe.
                  CREATED=0
                  SKIPPED_EXISTING=0
                  SKIPPED_NO_RULES=0
                  DROPPED_RULES=0
                  CREATED_DASH_IDS=""

                  while IFS= read -r NAME; do
                    if printf '%s\n' "$EXISTING" | grep -qxF "$NAME"; then
                      echo "paperless-dashboard-provision: saved view '$NAME' already exists - skipping (create-only)"
                      SKIPPED_EXISTING=$((SKIPPED_EXISTING + 1))
                      continue
                    fi

                    VIEW=$(jq -c --arg n "$NAME" '.[] | select(.name == $n)' ${viewsJson})

                    RULES=[]
                    DECLARED_RULES=$(printf '%s' "$VIEW" | jq '.filterRules | length')
                    IDX=0
                    while [ "$IDX" -lt "$DECLARED_RULES" ]; do
                      RULE_TYPE=$(printf '%s' "$VIEW" | jq -r ".filterRules[$IDX].ruleType")
                      TAG_NAME=$(printf '%s' "$VIEW" | jq -r ".filterRules[$IDX].tagName // \"\"") || TAG_NAME=""
                      if [ -n "$TAG_NAME" ]; then
                        TID=$(tag_id "$TAG_NAME")
                        if [ "$TID" = "MISSING" ]; then
                          echo "paperless-dashboard-provision: dropping rule $RULE_TYPE for '$NAME' - tag '$TAG_NAME' not found" >&2
                          DROPPED_RULES=$((DROPPED_RULES + 1))
                        else
                          RULES=$(printf '%s' "$RULES" | jq -c --argjson t "$RULE_TYPE" --arg v "$TID" '. + [{rule_type: $t, value: $v}]')
                        fi
                      else
                        LITERAL=$(printf '%s' "$VIEW" | jq -r ".filterRules[$IDX].value // \"\"")
                        RULES=$(printf '%s' "$RULES" | jq -c --argjson t "$RULE_TYPE" --arg v "$LITERAL" '. + [{rule_type: $t, value: $v}]')
                      fi
                      IDX=$((IDX + 1))
                    done

                    RESOLVED_RULE_COUNT=$(printf '%s' "$RULES" | jq 'length')
                    if [ "$DECLARED_RULES" -gt 0 ] && [ "$RESOLVED_RULE_COUNT" -eq 0 ]; then
                      echo "paperless-dashboard-provision: skipping view '$NAME' - none of its filter rules resolved (a rule-less view would show ALL documents)" >&2
                      SKIPPED_NO_RULES=$((SKIPPED_NO_RULES + 1))
                      continue
                    fi

                    BODY=$(printf '%s' "$VIEW" | jq -c --argjson rules "$RULES" \
                      '{name, icon, sort_field: .sortField, sort_reverse: .sortReverse, show_on_dashboard: .showOnDashboard, show_in_sidebar: .showInSidebar, filter_rules: $rules}')

                    NEW_ID=$(api POST /api/saved_views/ "$BODY" | jq -r '.id')
                    echo "paperless-dashboard-provision: created saved view '$NAME' (id=$NEW_ID, owner=$OWNER, rules=$RESOLVED_RULE_COUNT)"
                    CREATED=$((CREATED + 1))
                    if printf '%s' "$VIEW" | grep -q '"showOnDashboard":true'; then
                      CREATED_DASH_IDS="$CREATED_DASH_IDS $NEW_ID"
                    fi
                  done <<< "$(jq -r '.[].name' ${viewsJson})"

                  # 5. End-to-end assertion (phantom-green killer): every view
                  #    created in THIS run with showOnDashboard=true must
                  #    appear in the owner's dashboard_views_visible_ids (the
                  #    v9 additive merge). Views from PREVIOUS runs that the
                  #    user manually unchecked are deliberately NOT asserted
                  #    (create-only: user edits win).
                  for ID in $CREATED_DASH_IDS; do
                    if ! api GET /api/ui_settings/ | jq -e --argjson id "$ID" \
                        '.settings.saved_views.dashboard_views_visible_ids | index($id) != null' > /dev/null; then
                      echo "paperless-dashboard-provision: view id=$ID missing from dashboard_views_visible_ids after creation - visibility merge failed" >&2
                      exit 1
                    fi
                  done

                  # 6. Optional app title (cosmetic; WARN-never-fatal). The
                  #    config endpoint requires model permissions, so this
                  #    always uses the admin SUPERUSER token even when the
                  #    views belong to the SSO user.
                  if [ "${toString appTitleFlag}" = "true" ]; then
                    ADMIN_TOKEN_FILE=$(mktemp "''${STATE_DIRECTORY}/admin-token.XXXXXX")
                    if "$MANAGE" drf_create_token admin > "$ADMIN_TOKEN_FILE"; then
                      ATOKEN=$(grep -oE '[0-9a-f]{40}' "$ADMIN_TOKEN_FILE" | head -n1)
                      printf 'Authorization: Token %s\n' "$ATOKEN" > "$ADMIN_TOKEN_FILE"
                      CONFIG_RESP=$(curl -s -w '\n%{http_code}' --header @"$ADMIN_TOKEN_FILE" \
                        -H 'Accept: application/json' "$API_BASE/api/config/?page_size=1")
                      CONFIG_STATUS="''${CONFIG_RESP##*$'\n'}"
                      CONFIG_BODY="''${CONFIG_RESP%$'\n'*}"
                      CONFIG_ID=""
                      if [ "$CONFIG_STATUS" -ge 200 ] 2>/dev/null && [ "$CONFIG_STATUS" -lt 300 ] 2>/dev/null; then
                        CONFIG_ID=$(printf '%s' "$CONFIG_BODY" | jq -r '.results[0].id // empty') || CONFIG_ID=""
                      fi
                      if [ -n "$CONFIG_ID" ]; then
                        PATCH_STATUS=$(curl -s -o /dev/null -w '%{http_code}' --header @"$ADMIN_TOKEN_FILE" -X PATCH \
                          -H 'Content-Type: application/json' \
                          -d "$(jq -nc --arg t "$(cat ${appTitleFile})" '{app_title: $t}')" \
                          "$API_BASE/api/config/$CONFIG_ID/")
                        if printf '%s' "$PATCH_STATUS" | grep -qE '^2'; then
                          echo "paperless-dashboard-provision: app_title applied"
                        else
                          echo "paperless-dashboard-provision: WARN - PATCH /api/config/ -> HTTP $PATCH_STATUS, app_title not applied" >&2
                        fi
                      else
                        echo "paperless-dashboard-provision: WARN - could not resolve /api/config/ id (GET -> HTTP $CONFIG_STATUS), app_title not applied" >&2
                      fi
                    else
                      echo "paperless-dashboard-provision: WARN - admin token mint failed, app_title not applied" >&2
                    fi
                  fi

                  # 7. Declarative workflows (create-only by name). Each declared
                  #    workflow is POSTed in the shape the option rendered; one
                  #    that exists under the same name is left alone, its
                  #    enabled switch included (a disable made in the UI during
                  #    an incident must survive every deploy).
                  WORKFLOWS_CREATED=0
                  WORKFLOWS_SKIPPED=0
                  if [ "$(jq 'length' ${workflowsJson})" -gt 0 ]; then
                    EXISTING_WORKFLOWS=$(api GET "/api/workflows/?page_size=100000" | jq -r '.results[].name')
                    while IFS= read -r WF; do
                      [ -n "$WF" ] || continue
                      WF_NAME=$(printf '%s' "$WF" | jq -r '.name')
                      if printf '%s\n' "$EXISTING_WORKFLOWS" | grep -qxF "$WF_NAME"; then
                        echo "paperless-dashboard-provision: workflow '$WF_NAME' already exists - skipping (create-only)"
                        WORKFLOWS_SKIPPED=$((WORKFLOWS_SKIPPED + 1))
                        continue
                      fi
                      WF_ID=$(api POST /api/workflows/ "$WF" | jq -r '.id')
                      echo "paperless-dashboard-provision: created workflow '$WF_NAME' (id=$WF_ID)"
                      WORKFLOWS_CREATED=$((WORKFLOWS_CREATED + 1))
                    done <<< "$(jq -c '.[]' ${workflowsJson})"
                  fi

                  echo "paperless-dashboard-provision: done - owner=$OWNER created=$CREATED skipped_existing=$SKIPPED_EXISTING skipped_no_rules=$SKIPPED_NO_RULES dropped_rules=$DROPPED_RULES ensured_tags=$TAGS_CREATED ensured_fields=$FIELDS_CREATED ensured_doctypes=$DOCTYPES_CREATED matching_fixed=$MATCHING_FIXED ensured_workflows=$WORKFLOWS_CREATED workflow_skipped=$WORKFLOWS_SKIPPED dashboard_assertions=$(printf '%s' "$CREATED_DASH_IDS" | wc -w)"
                '';
              };
            }
            // {
              # Nightly PG-level dump of the paperless database (pg_dump custom
              # format, peer auth as the postgres superuser). The document
              # exporter alone is NOT a PG DR path: after the postgres cluster
              # leaves `@` snapshot coverage (postgres hot-db wave), the
              # manifest-based exporter becomes importer-only — the DB dump is
              # the fast restore path. miniflux-backup pattern; pool leaf via
              # the cv-backup dir-oneshot shape.
              paperless-db-backup-dir = mkPoolDirUnit {
                description = "Create Paperless PG backup directory on the HDD pool";
                directory = pgBackupDir;
                owner = "postgres";
              };

              paperless-db-backup = {
                description = "Paperless PostgreSQL backup (pg_dump custom format)";
                after = [
                  "postgresql.target"
                  "paperless-db-backup-dir.service"
                ];
                wants = [
                  "paperless-db-backup-dir.service"
                  "postgresql.target"
                ];
                # Detached DAS fails the run as a clean dependency error,
                # never 226/NAMESPACE (btrbk doctrine).
                unitConfig.RequiresMountsFor = [ pgBackupDir ];
                inherit onFailure;
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
                serviceConfig = lib.mkMerge [
                  {
                    Type = "oneshot";
                    User = "postgres";
                    Group = "postgres";
                    # The dump carries the auth-token table (superuser
                    # tokens): owner-only from birth, not by a later chmod.
                    UMask = "0077";
                    ExecStart = pkgs.writeShellScript "paperless-db-backup" ''
                      set -euo pipefail
                      dst="${pgBackupDir}/paperless-db-$(date +%Y-%m-%d).dump"
                      ${config.services.postgresql.package}/bin/pg_dump \
                        --format=custom --file="$dst" ${cfg.settings.PAPERLESS_DBNAME or "paperless"}
                      chmod 0600 "$dst"
                      # 14-day retention (cv/miniflux pattern): full dump nightly.
                      find ${pgBackupDir} -name "paperless-db-*.dump" -mtime +14 -delete
                      echo "paperless-db-backup: wrote $dst"
                    '';
                    ReadWritePaths = [ pgBackupDir ];
                  }
                  (serviceOneshotDefaults { })
                  ioTier.background
                ];
              };

              # Failed-tasks textfile collector (AI-max plan A12, 2026-10-02).
              # The web UI's Tasks view is otherwise the ONLY surface where
              # failed background tasks are visible — consume, classifier,
              # llm-index and (once the AI workflow lands) apply_ai_suggestions
              # failures could pile up unwatched for days. Counts
              # unacknowledged failures straight from PostgreSQL (peer auth,
              # paperless user) into the node-exporter textfile dir; the
              # registry Gatus check alerts on any non-zero count.
              # documents_paperlesstask.status values (3.1.3 == 3.2.x):
              # pending|started|success|failure|revoked.
              paperless-tasks-collector = {
                description = "Paperless - failed-tasks textfile collector";
                after = [ "postgresql.service" ];
                wants = [ "postgresql.service" ];
                inherit onFailure;
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
                serviceConfig = lib.mkMerge [
                  {
                    Type = "oneshot";
                    User = cfg.user;
                    ExecStart = pkgs.writeShellScript "paperless-tasks-collector" ''
                      set -euo pipefail
                      TF_DIR=/var/lib/prometheus-node-exporter/textfile_collectors
                      # ON_ERROR_STOP: psql exits 0 on SQL errors by default —
                      # without it a bad query emits an EMPTY value, defeats the
                      # fail-closed gate below and gets the whole .prom rejected
                      # (2026-10-03: t.slug era poisoned every paperless_tasks_*
                      # metric while collector_success still read 1).
                      PSQL="${config.services.postgresql.package}/bin/psql -tA -v ON_ERROR_STOP=1 -d ${
                        cfg.settings.PAPERLESS_DBNAME or "paperless"
                      }"

                      # Fail-closed (pocket-id busy pattern): a failed query
                      # round writes collector_success 0 and NO counts — the
                      # Gatus conditions then fire on both the success flag
                      # and the absent count lines.
                      fail=0
                      total="$($PSQL -c "SELECT count(*) FROM documents_paperlesstask WHERE status='failure' AND NOT acknowledged;" || fail=1)"
                      bytype="$($PSQL -c "SELECT 'paperless_tasks_failed_by_type{task_type=\"' || task_type || '\"} ' || count(*) FROM documents_paperlesstask WHERE status='failure' AND NOT acknowledged GROUP BY task_type;" || fail=1)"
                      pending="$($PSQL -c "SELECT count(*) FROM documents_paperlesstask WHERE status IN ('pending','started');" || fail=1)"
                      # AI-max plan A17: inbox depth (documents still carrying
                      # an inbox tag) and LLM-index freshness. The freshness
                      # is -1 while no successful llm_index task has
                      # EVER run (RAG dark era) — honest absence, not a fake
                      # zero-age.
                      # is_inbox_tag, not slug='inbox': paperless >= 3.1 moved
                      # Tag to TreeNodeModel and dropped the slug column
                      # (2026-10-03: "column t.slug does not exist").
                      inbox="$($PSQL -c "SELECT count(DISTINCT d.id) FROM documents_document d JOIN documents_document_tags dt ON dt.document_id = d.id JOIN documents_tag t ON t.id = dt.tag_id WHERE t.is_inbox_tag;" || fail=1)"
                      idxage="$($PSQL -c "SELECT COALESCE(EXTRACT(EPOCH FROM (now() - MAX(date_created)))::bigint, -1) FROM documents_paperlesstask WHERE task_type = 'llm_index' AND status = 'success';" || fail=1)"
                      # Encrypted-tag consistency (wrong-password detection,
                      # docs/todo/services.md companion row): documents still
                      # carrying the fallback "encrypted" tag (papersync tags
                      # uploads it could NOT decrypt) while a REAL decrypt
                      # password IS configured = decryption failing (wrong
                      # password), not decryption-unconfigured. The configured
                      # signal rides a LoadCredential COPY of the root-0400
                      # sops secret (PID 1 reads the source; this unit user
                      # only ever sees the copy); the PLACEHOLDER sentinel
                      # means the owner never pasted the real password
                      # (inert by design — sops.nix inboxclean-decrypt
                      # comment). t.name, not slug: paperless >= 3.1 dropped
                      # the slug column (same 2026-10-03 break as is_inbox_tag).
                      enc="$($PSQL -c "SELECT count(DISTINCT d.id) FROM documents_document d JOIN documents_document_tags dt ON dt.document_id = d.id JOIN documents_tag t ON t.id = dt.tag_id WHERE t.name = 'encrypted';" || fail=1)"
                      cred="$CREDENTIALS_DIRECTORY/decrypt-password"
                      if [ -r "$cred" ] && [ "$(< "$cred")" != "PLACEHOLDER" ]; then
                        decryptcfg=1
                      else
                        decryptcfg=0
                      fi

                      out=$(mktemp "$TF_DIR/paperless_tasks.XXXXXX")
                      {
                        echo "# HELP paperless_tasks_collector_success 1 = DB query round-trip succeeded, 0 = failed (fail-closed: count metrics are omitted)."
                        echo "# TYPE paperless_tasks_collector_success gauge"
                        echo "paperless_tasks_collector_success $(( 1 - fail ))"
                        if [ "$fail" -eq 0 ]; then
                          echo "# HELP paperless_tasks_failed_unack_total Unacknowledged FAILED paperless background tasks (all types)."
                          echo "# TYPE paperless_tasks_failed_unack_total gauge"
                          echo "paperless_tasks_failed_unack_total $total"
                          echo "# HELP paperless_tasks_failed_by_type Unacknowledged FAILED tasks per task_type (consume_file, train_classifier, llm_index, apply_ai_suggestions, ...)."
                          echo "# TYPE paperless_tasks_failed_by_type gauge"
                          printf '%s\n' "$bytype"
                          echo "# HELP paperless_tasks_pending_total Tasks waiting or running in the queue."
                          echo "# TYPE paperless_tasks_pending_total gauge"
                          echo "paperless_tasks_pending_total $pending"
                          echo "# HELP paperless_inbox_count Documents still carrying the inbox tag (unprocessed backlog)."
                          echo "# TYPE paperless_inbox_count gauge"
                          echo "paperless_inbox_count $inbox"
                          echo "# HELP paperless_llmindex_last_success_age_seconds Age of the last successful llm_index task; -1 = never run (RAG dark)."
                          echo "# TYPE paperless_llmindex_last_success_age_seconds gauge"
                          echo "paperless_llmindex_last_success_age_seconds ''${idxage:--1}"
                          echo "# HELP paperless_encrypted_tagged_docs Documents carrying the fallback 'encrypted' tag (papersync could not decrypt them at upload)."
                          echo "# TYPE paperless_encrypted_tagged_docs gauge"
                          echo "paperless_encrypted_tagged_docs $enc"
                          echo "# HELP paperless_decrypt_password_configured 1 = the sops decrypt password is present and NOT the PLACEHOLDER sentinel."
                          echo "# TYPE paperless_decrypt_password_configured gauge"
                          echo "paperless_decrypt_password_configured $decryptcfg"
                          # Consistency verdict (the Gatus-patted gate):
                          # NOT-configured is the known pre-go-live state
                          # (must never alarm); configured AND tagged > 0
                          # means decryption is failing with the configured
                          # password (the wrong-password class).
                          echo "# HELP paperless_encrypted_consistency_ok 1 = no wrong-password signature (password unconfigured OR zero encrypted-tagged docs)."
                          echo "# TYPE paperless_encrypted_consistency_ok gauge"
                          if [ "$decryptcfg" -eq 1 ] && [ "$enc" -gt 0 ]; then
                            echo "paperless_encrypted_consistency_ok 0"
                          else
                            echo "paperless_encrypted_consistency_ok 1"
                          fi
                        fi
                      } > "$out"
                      # mktemp creates 0600 and mv preserves it — node_exporter
                      # (own uid) then skips the whole file as unreadable
                      # (2026-10-03: every paperless_tasks_* metric dark).
                      chmod 0644 "$out"
                      mv "$out" "$TF_DIR/paperless_tasks.prom"
                    '';
                    # Sticky 1777 textfile dir (audit-textfile-tmp pattern).
                    ReadWritePaths = [ "/var/lib/prometheus-node-exporter/textfile_collectors" ];
                  }
                  (lib.optionalAttrs (config.sops.secrets ? paperless_decrypt_password) {
                    # Root-0400 sops secret exposed as a PID1-made credential
                    # copy — the collector user COMPARES it against the
                    # PLACEHOLDER sentinel without ever owning the secret
                    # file. Conditional: the secret is declared by sops.nix
                    # under the inboxclean svcEnabled gate.
                    LoadCredential = [ "decrypt-password:${config.sops.secrets.paperless_decrypt_password.path}" ];
                  })
                  (harden { ProtectSystem = "strict"; })
                  (serviceOneshotDefaults { })
                ];
              };
            };

          systemd.timers.paperless-tasks-collector = {
            description = "Paperless failed-tasks textfile collector (5m)";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = "*-*-* *:00/5:00";
              Persistent = true;
              RandomizedDelaySec = "30s";
            };
          };

          systemd.timers.paperless-db-backup = {
            description = "Nightly Paperless PostgreSQL backup";
            wantedBy = [ "timers.target" ];
            after = [ "mnt-pool.mount" ];
            timerConfig = {
              # 02:00 — staggered away from the exporter (01:30), miniflux
              # (02:45), cv (03:17), forgejo (03:30).
              OnCalendar = "*-*-* 02:00:00";
              RandomizedDelaySec = "10min";
              Persistent = true;
            };
          };

          # Service-integration registry entries: the document-exporter backup
          # freshness + the Pocket ID OIDC client (django-allauth;
          # callback path fixed by allauth URL routing, PKCE both sides)
          # ride the main entry; the four paperless units + Tika +
          # Gotenberg self-register for unit-state monitoring. The SSO-only
          # vHost (plain layer, /admin hard-block) stays hand-written in
          # caddy.nix; the login-page + sidecar Gatus checks stay in
          # gatus-config.nix's core list (multi-unit + body-pattern
          # semantics owned by the SSO bring-up).

          # Declare the Paperless admin group in Pocket ID (the IdP owns group
          # membership; PUT /user-groups/{id}/users is authoritative). Members
          # = the Pocket ID admin identity — the single human SSO user, whose
          # login is what provisions the paperless account. The options?-idiom
          # matches the integration registry: hosts that do not import
          # pocket-id.nix degrade to an empty (inert) definition.
          services.pocket-id-config = lib.optionalAttrs (options ? services.pocket-id-config) (
            lib.mkIf (cfg.enable && oidcProvisionEnabled && oidcEnabled) {
              provision.userGroups = [
                {
                  name = oidcAdminGroup;
                  friendlyName = "Paperless Administrators";
                  memberUsernames = [
                    config.services.pocket-id-config.provision.adminUser.username
                  ];
                }
              ];
            }
          );

          services.integration = lib.optionalAttrs (options ? services.integration) {
            paperless = {
              inherit (cfg) enable;
              subdomain = "paperless";
              inherit (cfg) port;
              # The vHost stays HAND-WRITTEN in caddy.nix (native OIDC plain
              # proxy + the /admin/* 403 hard-block + SSO-only semantics).
              # Layer "none" keeps DNS + tile derivation while caddy owns
              # the proxy — a registry "plain" layer here would silently
              # overwrite the /admin block (baseline-diff caught 2026-09-15).
              # (2026-10-25: the "tile derivation" this comment claimed did
              # not exist — no homepage field — until the tile-coverage
              # assertion caught it; the tile below is that fix.)
              vHost.layer = "none";
              homepage = {
                name = "Paperless";
                group = "Files";
                description = "Document Management (OCR, Office/E-Mail, AI, Archive)";
                icon = "paperless-ngx.png";
              };
              backup = {
                # Daily documentexporter output (01:30 + randomized delay).
                directory = "/mnt/pool/services/paperless/export";
                maxAgeHours = 25;
              };
              oidc = {
                name = "Paperless";
                clientId = "paperless";
                launchURL = "https://paperless.${config.networking.domain}";
                callbackURLs = [
                  "https://paperless.${config.networking.domain}/accounts/oidc/pocket-id/login/callback/"
                ];
                pkceEnabled = true;
              };
              checks = [
                {
                  # AI-max plan A12: failed-tasks textfile collector (5m).
                  # Anchored pat() forms — a bare pat(*metric 0*) would match
                  # the HELP comment and stay green at any value
                  # (2026-08-22 phantom-green class).
                  name = "Paperless Failed Tasks";
                  group = "Documents";
                  url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                  interval = "5m";
                  client.timeout = "10s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\npaperless_tasks_collector_success 1\n*)"
                    "[BODY] == pat(*\npaperless_tasks_failed_unack_total 0\n*)"
                  ];
                  alert = "Paperless has unacknowledged FAILED background tasks (or the tasks collector could not query the DB) — open Settings > Tasks in the paperless UI, then journalctl -u paperless-task-queue -u paperless-consumer. AI-workflow failures (apply_ai_suggestions) surface with a task_type label on paperless_tasks_failed_by_type.";
                }
                {
                  # Encrypted-tag consistency (wrong-password detection):
                  # green means NO wrong-password signature — the collector's
                  # COMPUTED verdict line (password unconfigured OR zero
                  # encrypted-tagged docs), not a bare absence (anchored
                  # pat() forms; 2026-08-22 phantom-green class).
                  name = "Paperless Encrypted Tag Consistency";
                  group = "Documents";
                  url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                  interval = "5m";
                  client.timeout = "10s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\npaperless_tasks_collector_success 1\n*)"
                    "[BODY] == pat(*\npaperless_encrypted_consistency_ok 1\n*)"
                  ];
                  alert = "Paperless: documents carry the 'encrypted' fallback tag while a decrypt password IS configured — decryption is failing (wrong password after go-live?); check journalctl -u inboxclean-sync + the affected statements. consistency_ok absent AND collector_success 0 = the collector could not query the DB (fail-closed).";
                }
              ];
            };
            # PG-level dump freshness (paperless-db-backup.timer, 02:00) —
            # separate entry so the exporter manifest and the DB dump are
            # watched independently by backup-coordination.
            paperless-db = {
              inherit (cfg) enable;
              vHost.layer = "none";
              backup = {
                directory = pgBackupDir;
                filePattern = "paperless-db-*.dump";
                maxAgeHours = 25;
              };
            };
            paperless-consumer = {
              inherit (cfg) enable;
              vHost.layer = "none";
              monitored = true;
            };
            paperless-scheduler = {
              inherit (cfg) enable;
              vHost.layer = "none";
              monitored = true;
            };
            paperless-task-queue = {
              inherit (cfg) enable;
              vHost.layer = "none";
              monitored = true;
            };
            paperless-web = {
              inherit (cfg) enable;
              vHost.layer = "none";
              monitored = true;
            };
            tika = {
              inherit (cfg) enable;
              vHost.layer = "none";
              monitored = true;
            };
            gotenberg = {
              inherit (cfg) enable;
              vHost.layer = "none";
              monitored = true;
            };
          };
        })
      ];
    };
}
