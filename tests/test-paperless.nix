# VM test for the Paperless-ngx service module (v3 wiring).
#
# Verifies the runtime behavior that nix eval CANNOT check:
#   1. All four paperless units start without crash-looping against the
#      PostgreSQL backend (database.createLocally — migrations + tantivy
#      reindex + superuser bootstrap in the scheduler preStart)
#   2. The web interface serves the real sign-in page
#   3. The v3 settings (AI endpoint, trash, filename format) land in the
#      unit environment
#   4. The trash dir is provisioned, and the exporter unit + timer exist
#   5. The paperless database + role exist in PostgreSQL
#   6. Layer 1 OIDC: the paperless-oidc-setup bridge degrades gracefully
#      without the Pocket ID secret, injects it when present, and the
#      reloaded web unit renders the Pocket ID provider button on the
#      login page (Django parsed the delivered JSON end-to-end)
#   7. Declarative dashboards: paperless-dashboard-provision runs at boot
#      (fallback owner, no-tags skip), creates saved views through the
#      token-authed REST API once tags resolve, lands them ON the dashboard
#      (v9 additive UiSettings visibility), and is create-only idempotent
#      with no token residue in the state dir
#   8. Relay-gated email settings render into the unit ENVIRONMENT (the
#      phantom-RED class: the pre-2026-09-05 smoke grepped
#      /var/lib/paperless/paperless.conf, a file NOTHING generates — the
#      nixpkgs module renders settings as Environment= directives)
#   9. PG-dump DR wiring: paperless-db-backup timer/service + the mount-gated
#      dir creator + the backup-coordination `paperless-db` registry fan-out
#      into the collector script and its rendered metrics
#
# Tika/Gotenberg are NOT enabled in this test (configureTika = false) —
# their closure (chromium + libreoffice) is multi-GB; the nixpkgs modules
# carry their own coverage, and the gatus endpoints verify them on the host.
{
  inputs,
}:
let
  paperlessFlakeOutput = (import ../modules/nixos/services/paperless.nix) { };
  paperlessNixosModule = paperlessFlakeOutput.flake.nixosModules.paperless;

  # Options-only imports: the paperless module reads
  # config.services.llama-rag.embeddingsAlias (embedding model name) and,
  # on the default llmUpstream, config.services.llama-chat (.enable for
  # its assertion, .port and .alias for the AI endpoint and model).
  fastflowlmNixosModule =
    (import ../modules/nixos/services/fastflowlm.nix { }).flake.nixosModules.fastflowlm;
  llamaRagNixosModule =
    (import ../modules/nixos/services/llama-rag.nix { }).flake.nixosModules.llama-rag;
  # Option-only mock (the pattern of test-paperless-triage.nix): no chat
  # server runs in the VM and no document reaches the AI workflow there.
  llamaChatOptionsMock = { lib, ... }: {
    options.services.llama-chat = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
      };
      port = lib.mkOption {
        type = lib.types.port;
        default = 8850;
      };
      alias = lib.mkOption {
        type = lib.types.str;
        default = "vm-mock-chat";
      };
    };
  };

  # fastflowlm.nix sets services.gatus-coverage-audit.allowPorts under
  # mkIf — the option PATH must exist in every eval importing the module,
  # even with the condition false (mkIf defers the value, not the
  # definition). On real hosts auto-discovery provides it; this minimal
  # eval must import the audit module itself.
  gatusCoverageAuditModule =
    ((import ../modules/nixos/services/gatus-coverage-audit.nix) { inherit inputs; })
    .flake.nixosModules.gatus-coverage-audit;

  # Option-only mock for the OIDC gate: paperless.nix reads
  # `services.pocket-id-config.enable or false` and falls back to
  # /var/lib/pocket-id for the dataDir (`or` idiom, dns-blocker pattern).
  # The full Pocket ID module is not needed — the secret file is placed
  # by hand and the bridge is exercised directly.
  pocketIdEnableMock =
    { lib, ... }:
    {
      options.services.pocket-id-config = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
        };
        # The integration registry fan-out appends the module's OIDC client
        # here when the (mocked) namespace exists — declare the leaf.
        provision.extraOidcClients = lib.mkOption {
          type = lib.types.listOf lib.types.attrs;
          default = [ ];
        };
        provision.enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
        };
        # The SSO group mapping (deab8469) appends a userGroups entry and
        # reads the admin username when OIDC provisioning is on — declare
        # both leaves so the mkIf'd definition lands somewhere in the mock.
        provision.userGroups = lib.mkOption {
          type = lib.types.listOf lib.types.attrs;
          default = [ ];
        };
        provision.adminUser.username = lib.mkOption {
          type = lib.types.str;
          default = "vm-admin";
        };
      };
    };

  # Option-only mock for the relay gate (pocketIdEnableMock pattern): the
  # paperless module reads services.mail-relay.enable (or-false idiom) and
  # services.mail-relay.fromAddress (unguarded). Declaring the options +
  # flipping enable renders the PAPERLESS_EMAIL_* env block WITHOUT pulling
  # postfix into this VM's closure (test-mail-relay.nix owns the real relay).
  mailRelayEnableMock =
    { lib, ... }:
    {
      options.services.mail-relay = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
        };
        fromAddress = lib.mkOption {
          type = lib.types.str;
          default = "noreply@larsartmann.cloud";
        };
      };
    };
in
{
  name = "paperless";

  nodes.machine =
    { lib, pkgs, ... }:
    {
      imports = [
        paperlessNixosModule
        fastflowlmNixosModule
        llamaRagNixosModule
        llamaChatOptionsMock
        # co-import: the module declares a services.integration entry (mkIf-wrapped options?-guard caveat, 2026-09-15)
        (import ../modules/nixos/services/integration.nix { }).flake.nixosModules.integration
        # co-import: the paperless-db registry entry fans into
        # services.backup-coordination.backups (options?-guard needs the
        # option to exist for the fan-out to land — asserted in step 9).
        (import ../modules/nixos/services/backup-coordination.nix { })
        .flake.nixosModules.backup-coordination
        gatusCoverageAuditModule
        pocketIdEnableMock
        mailRelayEnableMock
        ./mock-sops.nix
        ./test-helpers.nix
      ];

      virtualisation.memorySize = 4096;

      # The testScript pipes REST responses through jq (steps 10-13); the VM
      # root PATH needs it declared here — a module's unit `path` does not
      # reach the interactive shell.
      environment.systemPackages = [ pkgs.jq ];

      sops.secrets.paperless_admin_password = { };

      services.pocket-id-config.enable = true;
      # Provisioning ON: the SSO admin group (paperless-admins) is only
      # declared when the provisioner runs, so flip it to exercise the
      # group declaration + Step 4 rendering. The VM's mock Pocket ID has
      # no API (no pocket-id.service is imported), so the provision unit
      # never starts — its rendered script is inspected, not executed.
      services.pocket-id-config.provision.enable = true;

      # Boot-time fake: paperless-oidc-setup is ConditionPathExists-gated on
      # the Pocket ID client secret (LoadCredential cannot tolerate a missing
      # path). Seed one before the bridge so it runs for real at boot; the
      # skip/degradation semantics are asserted in step 8 of the script.
      # RemainAfterExit keeps later bridge restarts from re-pulling (and
      # re-seeding) it — an active(exited) oneshot start job is a no-op.
      systemd.services.vm-pocket-id-secret = {
        description = "VM test: fake Pocket ID client secret";
        wantedBy = [ "paperless-oidc-setup.service" ];
        before = [ "paperless-oidc-setup.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          mkdir -p /var/lib/pocket-id/client-secrets
          printf 'vm-test-secret' > /var/lib/pocket-id/client-secrets/paperless
          chmod 600 /var/lib/pocket-id/client-secrets/paperless
        '';
      };

      services.paperless = {
        enable = true;
        dataDir = lib.mkForce "/var/lib/paperless";
        configureTika = lib.mkForce false;
      };

      # Declarative dashboards (steps 9-12): exercised with the DEFAULT
      # saved-views spec — the boot run has no tags yet (both views skip),
      # the post-seed run creates one + skips the other, and the third run
      # proves create-only idempotency.
      services.paperless-dashboard.enable = true;

      # The native AI route of the default llmUpstream (2026-12-30): the
      # mock's enable satisfies the module's assertion; its port and alias
      # are asserted on the web unit's environment in step 3.
      services.llama-chat.enable = true;

      # One declared workflow (step 12b): created DISABLED by the boot run
      # of the provisioner and left alone by every later run.
      services.paperless-dashboard.workflows = [
        {
          name = "AI suggestions";
          enabled = false;
          triggers = [ "document-added" ];
          actions = [
            {
              fields = [
                "title"
                "tags"
              ];
              createMissing = true;
              overwriteExisting = true;
            }
            {
              fields = [ "correspondent" ];
            }
          ];
        }
      ];

      # Relay gate ON via the option-only mock (step 8) — renders the
      # PAPERLESS_EMAIL_* block without postfix.
      services.mail-relay.enable = true;

      # Collector half of the paperless-db fan-out assertion (step 9).
      services.backup-coordination.enable = true;
    };

  testScript = ''
    machine.start()

    # 1. PostgreSQL first (paperless units are ordered after it), then the
    #    paperless stack. The scheduler preStart runs the initial migration,
    #    tantivy reindex, and superuser bootstrap.
    machine.wait_for_unit("postgresql.service")
    machine.wait_for_unit("paperless-scheduler.service")
    machine.wait_for_unit("paperless-web.service")
    machine.wait_for_unit("paperless-consumer.service")
    machine.wait_for_unit("paperless-task-queue.service")

    # 2. Real sign-in page (functional check, mirrors the Gatus body pattern)
    machine.wait_for_open_port(2892, timeout=60)
    machine.succeed("curl -sf http://localhost:2892/accounts/login/ | grep -F 'Paperless-ngx sign in'")

    # 3. v3 settings present in the web unit environment
    env = machine.succeed("systemctl show paperless-web --property=Environment")
    #    The native AI route is the default llmUpstream (llama-chat, direct
    #    here because ai-meter is off in this VM): port and model alias
    #    come from services.llama-chat.
    assert "PAPERLESS_AI_LLM_ENDPOINT=http://127.0.0.1:8850/v1" in env, "AI endpoint missing from unit env"
    assert "PAPERLESS_AI_LLM_MODEL=vm-mock-chat" in env, "AI model missing from unit env"
    assert "PAPERLESS_AI_LLM_ENDPOINT=http://127.0.0.1:52625/v1" not in env, "AI endpoint still names the FastFlowLM port"
    assert "PAPERLESS_AI_LLM_EMBEDDING_BACKEND=openai-like" in env, "embedding backend missing from unit env"
    assert "PAPERLESS_AI_LLM_EMBEDDING_ENDPOINT=http://127.0.0.1:8848/v1" in env, "embedding endpoint missing from unit env"
    assert "PAPERLESS_AI_LLM_EMBEDDING_MODEL=bge-m3" in env, "embedding model missing from unit env"
    assert "PAPERLESS_TRASH_DIR=/var/lib/paperless/trash" in env, "trash dir setting missing from unit env"
    assert "PAPERLESS_FILENAME_FORMAT={{ created_year }}/{{ correspondent }}/{{ title }}" in env, "filename format missing from unit env"
    assert "PAPERLESS_DBHOST=/run/postgresql" in env, "postgres backend missing from unit env"
    # Duplicate rejection (2026-09-03 incident: per-account papersync uploads
    # stored byte-identical copies because the paperless default only warns).
    assert "PAPERLESS_CONSUMER_DELETE_DUPLICATES=true" in env, "duplicate rejection missing from unit env"

    # 3a. A11 AI-suggestion tuning (2026-10-03 wave): suggestion language
    #     pinned to German and the nightly LLM index moved off the paperless
    #     default (10 2 * * * — which landed inside the 02:00–03:00 NPU
    #     contention window) to 03:30. INDEX_TASK_CRON exists only on
    #     paperless-ngx 3.2.x (custom.py env parser): inert on 3.1.3,
    #     live after the version ride — the assertion pins the ENV RENDER
    #     (the config surface SystemNix owns), not the task behavior.
    assert "PAPERLESS_AI_LLM_OUTPUT_LANGUAGE=German" in env, "AI output language missing from unit env"
    assert "PAPERLESS_LLM_INDEX_TASK_CRON=30 3 * * *" in env, "LLM index cron missing from unit env"

    # 3b. OIDC role mapping (deab8469): Pocket ID `groups` claim → Django
    #     roles. The claim is emitted ONLY when the client requests the
    #     `groups` scope; the SUPERUSER/STAFF group names must equal the
    #     group declared in Pocket ID (single-source oidcAdminGroup).
    #     FAIL CLOSED: a missing/empty claim demotes on every login.
    assert "PAPERLESS_SOCIAL_ACCOUNT_SYNC_GROUPS_CLAIM=groups" in env, "groups-claim mapping missing from unit env"
    assert "PAPERLESS_SOCIAL_ACCOUNT_SYNC_SUPERUSER_GROUP=paperless-admins" in env, "superuser-group mapping missing from unit env"
    assert "PAPERLESS_SOCIAL_ACCOUNT_SYNC_STAFF_GROUP=paperless-admins" in env, "staff-group mapping missing from unit env"

    # 8. Relay-gated email settings render as Environment= directives — the
    #    settings surface the config ACTUALLY lands on (the old smoke's
    #    /var/lib/paperless/paperless.conf grep was a permanent phantom-RED:
    #    nothing generates that file).
    assert "PAPERLESS_EMAIL_HOST=127.0.0.1" in env, "relay host missing from unit env"
    assert "PAPERLESS_EMAIL_PORT=25" in env, "relay port missing from unit env"
    assert "PAPERLESS_EMAIL_FROM=noreply@larsartmann.cloud" in env, "relay from-address missing from unit env"
    assert "PAPERLESS_EMAIL_USE_TLS=false" in env, "relay TLS flag missing from unit env"

    # 4. Trash dir provisioned; exporter unit + timer wired
    machine.succeed("test -d /var/lib/paperless/trash")
    machine.succeed("systemctl is-enabled paperless-exporter.timer")

    # 5. Database + role exist in the shared PostgreSQL
    machine.succeed("runuser -u postgres -- psql -tAc \"SELECT 1 FROM pg_database WHERE datname='paperless'\" | grep -q 1")
    machine.succeed("runuser -u postgres -- psql -tAc \"SELECT 1 FROM pg_roles WHERE rolname='paperless'\" | grep -q 1")

    # 6. Layer 1 OIDC — bridge ran at boot with the fake secret: the env file
    #    carries the injected secret + provider structure on ONE line, plus
    #    the two password-login-off flags (three lines total).
    machine.wait_for_unit("paperless-oidc-setup.service")
    machine.succeed("grep -q 'vm-test-secret' /var/lib/paperless-oidc/pocket-id.env")
    machine.succeed("grep -q 'client_id' /var/lib/paperless-oidc/pocket-id.env")
    machine.succeed("grep -q 'token_auth_method' /var/lib/paperless-oidc/pocket-id.env")
    machine.succeed("grep -q '^PAPERLESS_SOCIALACCOUNT_PROVIDERS=' /var/lib/paperless-oidc/pocket-id.env")
    machine.succeed("grep -q '^PAPERLESS_DISABLE_REGULAR_LOGIN=true$' /var/lib/paperless-oidc/pocket-id.env")
    machine.succeed("grep -q '^PAPERLESS_REDIRECT_LOGIN_TO_SSO=true$' /var/lib/paperless-oidc/pocket-id.env")
    assert "PAPERLESS_APPS=allauth.socialaccount.providers.openid_connect" in env, "allauth provider app missing from unit env"
    assert "PAPERLESS_SOCIAL_AUTO_SIGNUP=true" in env, "social auto-signup missing from unit env"
    envfiles = machine.succeed("systemctl show paperless-web --property=EnvironmentFiles")
    assert "/var/lib/paperless-oidc/pocket-id.env" in envfiles, "OIDC env file not attached to paperless-web"
    #    The provider SCOPE must request `groups` — without it Pocket ID omits
    #    the claim (claims_service.go) and the role mapping above fails closed.
    #    The Pocket ID-side group declaration itself is eval-asserted in
    #    paperless.nix (the VM's option-only mock has no provisioner unit).
    machine.succeed("grep -q '\"groups\"' /var/lib/paperless-oidc/pocket-id.env")

    # 7. SSO-only mode live: the login page still renders (200) but with the
    #    password form GONE (PAPERLESS_DISABLE_REGULAR_LOGIN), the Pocket ID
    #    provider form present (Django parsed the delivered provider JSON
    #    end-to-end), and the auto-submit script mounted
    #    (PAPERLESS_REDIRECT_LOGIN_TO_SSO is a CLIENT-SIDE redirect —
    #    paperless's login template auto-submits the first provider form via
    #    JS; there is no 302, verified against the upstream template).
    login_page = machine.succeed(
      "curl -sf --retry 15 --retry-delay 2 --retry-all-errors 'http://localhost:2892/accounts/login/?next=/'"
    )
    assert "oidc/pocket-id" in login_page, "Pocket ID provider form missing from login page"
    assert "getElementById" in login_page, "SSO auto-submit script missing (PAPERLESS_REDIRECT_LOGIN_TO_SSO not parsed)"
    assert 'type="password"' not in login_page, "password form still present (PAPERLESS_DISABLE_REGULAR_LOGIN not parsed)"

    # 8. Degradation semantics: with the secret gone the bridge must SKIP
    #    cleanly (ConditionPathExists → inactive, NOT failed — LoadCredential
    #    would exit 243/CREDENTIALS), and removing the env file must
    #    AUTOMATICALLY restore the password login form — the disable flags
    #    ride in the same env file, so bridge degradation = break-glass on.
    #    The fake-secret helper stays active(exited) — RemainAfterExit makes
    #    its re-pull a no-op, so it does NOT re-seed the secret.
    machine.succeed("rm /var/lib/pocket-id/client-secrets/paperless")
    machine.succeed("systemctl restart paperless-oidc-setup.service")
    machine.succeed("test \"$(systemctl is-active paperless-oidc-setup.service)\" = inactive")
    machine.succeed("rm -f /var/lib/paperless-oidc/pocket-id.env")
    machine.succeed("systemctl restart paperless-web.service")
    machine.wait_for_unit("paperless-web.service")
    machine.succeed(
      "curl -sf --retry 15 --retry-delay 2 --retry-all-errors http://localhost:2892/accounts/login/ | grep -F 'Paperless-ngx sign in'"
    )
    machine.succeed(
      "curl -sf http://localhost:2892/accounts/login/ | grep -F 'type=\"password\"'"
    )

    # 9. Dashboard provisioner: ran at boot (wantedBy paperless-web),
    #    resolved the fallback owner (no SocialAccount exists in the VM),
    #    created nothing (neither the gmail nor the encrypted tag exists
    #    yet — both default views hit the no-resolvable-rules skip).
    machine.wait_for_unit("paperless-dashboard-provision.service")
    machine.succeed("journalctl -u paperless-dashboard-provision.service --no-pager | grep -F 'falling back to admin'")
    machine.succeed("journalctl -u paperless-dashboard-provision.service --no-pager | grep -F \"skipping view 'Gmail Archive'\"")

    # 10. Seed the gmail tag via the API — proves TokenAuthentication with
    #     a drf_create_token-minted key end-to-end (the exact auth path the
    #     provisioner uses). The encrypted tag stays absent ON PURPOSE: the
    #     next step then covers BOTH the created and the skipped path.
    token = machine.succeed(
      "runuser -u paperless -- /run/current-system/sw/bin/paperless-manage drf_create_token admin | grep -oE '[0-9a-f]{40}'"
    ).strip()
    machine.succeed(
      f"curl -sf -H 'Authorization: Token {token}' -H 'Content-Type: application/json' "
      "-d '{\"name\":\"gmail\"}' http://localhost:2892/api/tags/"
    )

    # 11. Re-run the provisioner: Gmail Archive now resolves its tag and is
    #     created ON the dashboard (API v9 legacy visibility = the additive
    #     UiSettings merge); Encrypted still skips (tag absent). The
    #     ui_settings membership check is the phantom-green killer.
    machine.succeed("systemctl restart paperless-dashboard-provision.service")
    machine.wait_for_unit("paperless-dashboard-provision.service")
    machine.succeed("journalctl -u paperless-dashboard-provision.service --no-pager | grep -F \"created saved view 'Gmail Archive'\"")
    machine.succeed("journalctl -u paperless-dashboard-provision.service --no-pager | grep -F \"skipping view 'Encrypted (needs attention)'\"")
    view_id = machine.succeed(
      f"curl -sf -H 'Authorization: Token {token}' -H 'Accept: application/json; version=9' "
      "'http://localhost:2892/api/saved_views/?page_size=100000' "
      "| jq -r '.results[] | select(.name == \"Gmail Archive\") | .id'"
    ).strip()
    assert view_id != "", "Gmail Archive saved view missing after provisioning"
    machine.succeed(
      f"curl -sf -H 'Authorization: Token {token}' http://localhost:2892/api/ui_settings/ "
      f"| jq -e --argjson id {view_id} '.settings.saved_views.dashboard_views_visible_ids | index($id) != null'"
    )

    # 12. Idempotency: create-only — a third run skips, count unchanged,
    #     and the token file cleanup left nothing behind in the state dir.
    machine.succeed("systemctl restart paperless-dashboard-provision.service")
    machine.wait_for_unit("paperless-dashboard-provision.service")
    machine.succeed("journalctl -u paperless-dashboard-provision.service --no-pager | grep -F \"saved view 'Gmail Archive' already exists - skipping\"")
    count = machine.succeed(
      f"curl -sf -H 'Authorization: Token {token}' http://localhost:2892/api/saved_views/ | jq '.count'"
    ).strip()
    assert count == "1", f"expected exactly 1 saved view, got {count}"
    machine.succeed("test -z \"$(ls -A /var/lib/paperless-dashboard)\" ")

    # 12b. Declarative workflows (2026-12-30), create-only by name: the boot
    #     run created the declared "AI suggestions" workflow DISABLED (its
    #     go-live is a switch in the UI), every later run skipped it, and
    #     the API holds what the option rendered: trigger 2 (document
    #     added), two Apply AI suggestions actions (type 8) with their own
    #     create-missing and overwrite switches.
    machine.succeed("journalctl -u paperless-dashboard-provision.service --no-pager | grep -F \"created workflow 'AI suggestions'\"")
    machine.succeed("journalctl -u paperless-dashboard-provision.service --no-pager | grep -F \"workflow 'AI suggestions' already exists - skipping\"")
    machine.succeed("journalctl -u paperless-dashboard-provision.service --no-pager | grep -F 'ensured_workflows=1 workflow_skipped=0'")
    machine.succeed("journalctl -u paperless-dashboard-provision.service --no-pager | grep -F 'ensured_workflows=0 workflow_skipped=1'")
    machine.succeed(
      f"curl -sf -H 'Authorization: Token {token}' 'http://localhost:2892/api/workflows/?page_size=100000'"
      " | jq -e '[.results[] | select(.name == \"AI suggestions\")] | length == 1'"
    )
    machine.succeed(
      f"curl -sf -H 'Authorization: Token {token}' 'http://localhost:2892/api/workflows/?page_size=100000'"
      " | jq -e '.results[] | select(.name == \"AI suggestions\")"
      " | (.enabled == false) and (.triggers | map(.type) == [2])"
      "   and (.actions | map(.type) == [8, 8])"
      "   and (.actions[0].ai_suggestion_fields == [\"title\", \"tags\"])"
      "   and (.actions[0].ai_create_missing == true) and (.actions[0].ai_overwrite_existing == true)"
      "   and (.actions[1].ai_suggestion_fields == [\"correspondent\"])"
      "   and (.actions[1].ai_create_missing == false) and (.actions[1].ai_overwrite_existing == false)'"
    )

    # 13. PG-dump DR wiring (2026-09-21): nightly timer + peer-auth service
    #     + mount-gated dir creator + the backup-coordination paperless-db
    #     registry row reaching the collector END-TO-END (script + rendered
    #     metrics — a future rename cannot silently break the deploy.sh
    #     provisioner wiring or the DR freshness watch).
    machine.succeed("systemctl is-enabled paperless-db-backup.timer")
    machine.succeed("systemctl cat paperless-db-backup.timer | grep -q '02:00:00'")
    #     Nix renders the boolean as `Persistent=true` on disk (systemd
    #     normalizes to `yes` only at runtime) — grep the on-disk form.
    machine.succeed("systemctl cat paperless-db-backup.timer | grep -q 'Persistent=true'")
    machine.succeed("systemctl cat paperless-db-backup.service | grep -q 'User=postgres'")
    machine.succeed("systemctl cat paperless-db-backup.service | grep -q 'pg_dump'")
    machine.succeed("systemctl list-unit-files | grep -q '^paperless-db-backup-dir.service'")
    machine.succeed("systemctl start backup-health-metrics.service")
    machine.wait_for_file("/var/lib/prometheus-node-exporter/textfile_collectors/backups.prom")
    machine.succeed(
      "grep -q 'backup_healthy{backup=\"paperless-db\"}' /var/lib/prometheus-node-exporter/textfile_collectors/backups.prom"
    )

    print("Paperless v3 wiring verified — units up, PG backend, AI env, relay-gated email env, trash, exporter, Pocket ID OIDC bridge, SSO-only + auto-break-glass, declarative dashboards (create-only + v9 visibility + idempotent), PG-dump DR wiring + backup-coordination fan-out")
  '';
}
