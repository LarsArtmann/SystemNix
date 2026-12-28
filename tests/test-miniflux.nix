# VM test for the Miniflux service module (modules/nixos/services/miniflux.nix).
#
# Verifies the runtime behavior nix eval CANNOT check:
#   1. miniflux boots against a real PostgreSQL (createDatabaseLocally:
#      migrations + CREATE_ADMIN bootstrap) and answers /healthcheck
#   2. The login page renders HTML and the sops-provided admin credentials
#      authenticate against the REST API (end-to-end EnvironmentFile chain)
#   3. Layer 1 OIDC wiring lands in the unit: OAUTH2_* env + LoadCredential of
#      the Pocket ID client secret (fake-seeded — LoadCredential cannot
#      tolerate a missing path). The OIDC gate's curl probe is neutered
#      because auth.home.lan cannot exist inside the VM.
#   4. The backup chain lands dumps on a REAL mounted pool (virtualisation
#      fileSystems — the plain fileSystems vanish trap, test-cv 2026-09-02):
#      the mount-gated dir oneshot creates the postgres-owned leaf, pg_dump
#      writes a PGDMP-magic artifact, and the timer carries the Persistent
#      catch-up PLUS a boot-settled second trigger (a catch-up that fires
#      before the DAS enumerates is lost with its stamp already written).
#   5. The declarative Pocket ID account link (miniflux-oidc-setup):
#      auto-resolves the single Pocket ID user's id (== OIDC sub) from a
#      fixture SQLite, converges users.openid_connect_id, is idempotent on
#      re-run ("already linked"), and records the change in its journal.
#   6. Declarative feeds (miniflux-feeds-setup): creates a declared feed and
#      its category, is idempotent on re-run, re-applies a title changed in
#      the DB, leaves an UNdeclared feed alone, and lifts the parsing-error
#      cap.
#   7. The local-auth switch, one node per posture. The unit carries
#      DISABLE_LOCAL_AUTH=1 iff services.miniflux.disableLocalAuth is set AND
#      the Pocket ID stack is on. SSO-only (`ssoonly`): the page loses its
#      password form, keeps the Pocket ID link, and the API answers 401 to
#      the admin password — the shape the go-live gate warns about, so it is
#      read from the page and the API, not from the unit alone. The option
#      without the OIDC stack (`nooidc`) is inert: miniflux refuses to start
#      with the variable and no other authentication source
#      (internal/config/parser.go), so the module emits it only under OIDC
#      and the password keeps signing in. `machine` is the control of both.
_:
let
  minifluxFlakeOutput = (import ../modules/nixos/services/miniflux.nix) { };
  minifluxModule = minifluxFlakeOutput.flake.nixosModules.miniflux;

  # Options-only mock: the module reads services.pocket-id-config.{enable,
  # provision.enable} and falls back to /var/lib/pocket-id for the dataDir
  # (`or` idiom, dns-blocker pattern) — the full Pocket ID module is not
  # needed in the VM.
  pocketIdConfigMock =
    { lib, ... }:
    {
      options.services.pocket-id-config = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
        };
        provision.enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
        };
        # The integration registry fan-out appends miniflux's OIDC client
        # here when the (mocked) namespace exists — declare the leaf.
        provision.extraOidcClients = lib.mkOption {
          type = lib.types.listOf lib.types.attrs;
          default = [ ];
        };
      };
    };

  adminUser = "admin";
  adminPassword = "vm-test-password";
  minifluxPort = 8101;

  # One node of the test: the module list and the boot-time fixtures every
  # leg needs. `oidc` is the Pocket ID stack (the mocked namespace the module
  # reads), `disableLocalAuth` the option under test, `extra` the leg's own
  # configuration (step 5 and 6 run on the default node alone).
  minifluxNode =
    {
      oidc ? true,
      disableLocalAuth ? false,
      extra ? { },
    }:
    { lib, pkgs, ... }:
    {
      imports = [
        minifluxModule
        # miniflux.nix declares a services.integration.miniflux registry
        # entry — the integration module must be co-imported. The
        # options?-guard inside the entry does NOT survive cfg.enable: the
        # enclosing config's mkIf(true) wraps the (empty) optionalAttrs
        # result and an mkIf-wrapped definition at an undeclared path is
        # still collected (flake-check failure 2026-09-15).
        (import ../modules/nixos/services/integration.nix { }).flake.nixosModules.integration
        # co-import: miniflux.nix declares an unconditional services.catalog
        # entry (ADR-008) — the catalog option lives in catalog.nix.
        (import ../modules/nixos/services/catalog.nix { }).flake.nixosModules.catalog
        pocketIdConfigMock
        ./mock-sops.nix
        ./test-helpers.nix
        # Real mounted HDD pool (tests/shared.nix poolDiskFixture — the
        # test-cv recipe; the mkVMOverride trap is documented there).
        (import ./shared.nix lib).poolDiskFixture
        extra
      ];

      system.stateVersion = "25.11";
      virtualisation.memorySize = 2048;
      # networking.domain is already pinned to "test.local" by test-helpers.nix
      # — the OIDC-wiring assertions below assert against that derived value.

      services.miniflux = {
        enable = true;
        inherit disableLocalAuth;
      };
      services.pocket-id-config.enable = oidc;
      services.pocket-id-config.provision.enable = oidc;

      systemd.services = {
        miniflux = {
          # miniflux.service hangs off late-applications.target in production
          # (the 2026-10-26 boot-critical-chain trim; test-cv pattern): the
          # VM imports only the module, so nothing pulls the unit and step 1
          # fails "inactive, no pending jobs". Pull it via multi-user.target.
          wantedBy = lib.mkForce [ "multi-user.target" ];
          # The OIDC gate curls https://auth.home.lan — unresolvable in the
          # VM. Neuter ONLY the probe; the LoadCredential/OAUTH2 assertions
          # below still pin the real wiring.
          serviceConfig.ExecStartPre = lib.mkForce [ ];
        };
      }
      // lib.optionalAttrs oidc {
        # Boot-time fake Pocket ID client secret (test-paperless pattern):
        # miniflux.service carries LoadCredential on that path, and the unit
        # fails to LOAD if the source file is missing. Also seeds the fake
        # Pocket ID SQLite (single user 'vmadmin' — deliberately DIFFERENT
        # from the miniflux admin username so step 5 proves auto-resolution
        # links by uniqueness, never by name).
        vm-pocket-id-secret = {
          description = "VM test: fake Pocket ID client secret + user DB";
          wantedBy = [ "miniflux.service" ];
          before = [ "miniflux.service" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          path = [ pkgs.sqlite ];
          script = ''
            mkdir -p /var/lib/pocket-id/client-secrets /var/lib/pocket-id/data
            printf 'vm-fake-oidc-client-secret' > /var/lib/pocket-id/client-secrets/miniflux
            if [ ! -f /var/lib/pocket-id/data/pocket-id.db ]; then
              sqlite3 /var/lib/pocket-id/data/pocket-id.db "CREATE TABLE users (id TEXT PRIMARY KEY, username TEXT, email TEXT);"
              sqlite3 /var/lib/pocket-id/data/pocket-id.db "INSERT INTO users (id, username, email) VALUES ('vm-sub-uuid-0001', 'vmadmin', 'vmadmin@test.local');"
            fi
          '';
        };
      };

      # sops mock: point the admin-credentials secret at a plain etc file so
      # CREATE_ADMIN has real content (an empty mock file would make miniflux
      # refuse to start — ADMIN_USERNAME/ADMIN_PASSWORD are mandatory).
      sops.secrets."miniflux_admin_credentials".path = "/etc/miniflux-test-credentials";
      environment.etc."miniflux-test-credentials".text = ''
        ADMIN_USERNAME=${adminUser}
        ADMIN_PASSWORD=${adminPassword}
      '';
    };
in
{
  name = "miniflux";

  nodes = {
    # The default posture of evo-x2: OIDC wired, password form enabled.
    machine = minifluxNode {
      extra = {
        services.miniflux.oidcLink.enable = true;
        services.miniflux.feedsUser = adminUser;
        services.miniflux.feeds = [
          {
            url = "https://feeds.test.local/declared.xml";
            title = "Declared Feed, it's quoted";
            category = "Declared Category";
          }
          {
            url = "https://feeds.test.local/no-category.xml";
            title = "No Category Feed";
          }
        ];
      };
    };
    # SSO-only: the flip the go-live gate of the runbook waits for.
    ssoonly = minifluxNode { disableLocalAuth = true; };
    # The option set where the Pocket ID stack is off: it must stay inert.
    nooidc = minifluxNode {
      oidc = false;
      disableLocalAuth = true;
    };
  };

  testScript = ''
    start_all()

    # 1. Service + DB bootstrap (migrations + CREATE_ADMIN run pre-listen)
    machine.wait_for_unit("miniflux.service", timeout=180)
    machine.wait_for_open_port(${toString minifluxPort}, timeout=120)
    health = machine.succeed("curl -sf http://127.0.0.1:${toString minifluxPort}/healthcheck")
    assert health.strip() == "OK", f"/healthcheck must answer OK, got: {health!r}"

    # 2. Login page renders; admin credentials from the env file authenticate
    page = machine.succeed("curl -sf http://127.0.0.1:${toString minifluxPort}/")
    assert "<html" in page, "login page must render HTML"
    # Local auth on: the password form renders, and the IdP's sign-in link
    # with it. Both are the control for the SSO-only node of step 7.
    assert 'name="password"' in page, "the default posture must render the password form"
    assert "/oauth2/oidc/redirect" in page, "the OIDC sign-in link must render"
    me = machine.succeed(
      "curl -sf -u '${adminUser}:${adminPassword}' http://127.0.0.1:${toString minifluxPort}/v1/me"
    )
    assert '"username"' in me, f"admin API auth failed, got: {me!r}"

    # 3. Layer 1 OIDC wiring in the unit (env + credential bind)
    unit = machine.succeed("systemctl cat miniflux")
    for needle in [
        "OAUTH2_PROVIDER=oidc",
        "OAUTH2_CLIENT_SECRET_FILE=%d/miniflux-oidc-secret",
        "OAUTH2_OIDC_DISCOVERY_ENDPOINT=https://auth.test.local",
        "OAUTH2_USER_CREATION=1",
        "LoadCredential=",
    ]:
        assert needle in unit, f"missing OIDC wiring {needle!r} in unit"
    assert "DISABLE_LOCAL_AUTH" not in unit, (
        "the default posture (disableLocalAuth unset) must not carry "
        "DISABLE_LOCAL_AUTH: with it the password break-glass is gone"
    )
    machine.succeed("test -f /var/lib/pocket-id/client-secrets/miniflux")

    # 4. Pool-mounted backup chain (findmnt pins the REAL mount — the
    # root-fs shadow-dir class)
    machine.succeed("findmnt -n -o FSTYPE /mnt/pool | grep -q btrfs")
    machine.wait_for_unit("miniflux-backup-dir.service")
    machine.succeed("test -d /mnt/pool/backups/miniflux")
    owner = machine.succeed("stat -c %U /mnt/pool/backups/miniflux").strip()
    assert owner == "postgres", f"backup dir must be postgres-owned, got: {owner!r}"
    machine.systemctl("start miniflux-backup.service")
    dumps = machine.succeed("ls /mnt/pool/backups/miniflux")
    assert ".dump" in dumps, f"no pg_dump artifact landed, got: {dumps!r}"
    magic = machine.succeed(
      "head -c 5 /mnt/pool/backups/miniflux/miniflux-*.dump"
    )
    assert magic == "PGDMP", f"artifact is not a pg_dump custom file, magic: {magic!r}"
    machine.succeed("systemctl list-timers | grep -q miniflux-backup")
    timer = machine.succeed("systemctl cat miniflux-backup.timer")
    assert "Persistent=true" in timer, (
        "a non-persistent nightly timer never catches up after a boot that "
        "happens after the scheduled time"
    )
    assert "OnBootSec=10min" in timer, (
        "the Persistent catch-up fires before the DAS enumerates and a run lost "
        "to the mount's device timeout is never replayed: the pool-resident "
        "timer needs a boot-settled second trigger"
    )

    # 5. Declarative Pocket ID account link (auto mode: one user per side)
    machine.wait_for_unit("miniflux-oidc-setup.service", timeout=120)
    journal = machine.succeed("journalctl -u miniflux-oidc-setup --no-pager")
    assert "linked miniflux user" in journal, f"link did not run, journal: {journal!r}"
    assert "vm-sub-uuid-0001" in journal, f"resolved sub missing from journal: {journal!r}"
    linked = machine.succeed(
      "runuser -u postgres -- psql -d miniflux -tAc \"SELECT openid_connect_id FROM users WHERE username='admin'\""
    ).strip()
    assert linked == "vm-sub-uuid-0001", f"openid_connect_id not converged, got: {linked!r}"
    # The runbook's gate-proof read (docs/services/miniflux.md, "Gate proof"
    # 1): the statement is proven here in the shape the runbook prints it.
    gate_rows = machine.succeed(
      "runuser -u postgres -- psql -d miniflux -Atc \"SELECT username, openid_connect_id IS NOT NULL AS linked FROM users;\""
    ).strip()
    assert gate_rows == "admin|t", f"the runbook's gate read must print admin|t, got: {gate_rows!r}"
    # Idempotent convergence: a re-run (deploy.sh provisioner loop) no-ops.
    machine.succeed("systemctl restart miniflux-oidc-setup.service")
    rerun = machine.succeed("journalctl -u miniflux-oidc-setup --no-pager")
    assert "already linked" in rerun, f"re-run not idempotent, journal: {rerun!r}"

    # 6. Declarative feeds: create + category, idempotent, re-apply, additive
    feeds_sql = (
        "runuser -u postgres -- psql -d miniflux -tAc \"%s\""
    )
    machine.wait_for_unit("miniflux-feeds-setup.service", timeout=120)
    feeds_journal = machine.succeed("journalctl -u miniflux-feeds-setup --no-pager")
    assert "converged" in feeds_journal, f"feeds converge did not finish, journal: {feeds_journal!r}"
    rows = machine.succeed(
        feeds_sql
        % "SELECT title || '|' || feed_url || '|' || category_id FROM feeds ORDER BY feed_url"
    )
    assert "Declared Feed, it's quoted|https://feeds.test.local/declared.xml|" in rows, (
        f"declared feed missing (quote escaping?): {rows!r}"
    )
    assert "No Category Feed|https://feeds.test.local/no-category.xml|1" in rows, (
        f"feed without category must land in the first category: {rows!r}"
    )
    category = machine.succeed(
        feeds_sql % "SELECT title FROM categories WHERE id = (SELECT category_id FROM feeds WHERE feed_url = 'https://feeds.test.local/declared.xml')"
    ).strip()
    assert category == "Declared Category", f"category not created/attached, got: {category!r}"
    # A feed the config does not declare must survive every converge, and a
    # drifted title must be re-applied by the next one.
    machine.succeed(
        feeds_sql
        % "INSERT INTO feeds (user_id, category_id, title, feed_url, site_url) VALUES (1, 1, 'UI Feed', 'https://feeds.test.local/ui.xml', 'https://feeds.test.local')"
    )
    machine.succeed(
        feeds_sql
        % "UPDATE feeds SET title = 'Drifted', parsing_error_count = 3 WHERE feed_url = 'https://feeds.test.local/ui.xml'"
    )
    machine.systemctl("restart miniflux-feeds-setup.service")
    after = machine.succeed(
        feeds_sql
        % "SELECT title || '|' || parsing_error_count || '|' || category_id FROM feeds ORDER BY feed_url"
    )
    assert "Drifted|0|1" in after, f"undeclared feed must survive with its error cap lifted: {after!r}"
    assert len([line for line in after.splitlines() if line.strip()]) == 3, f"converge must not duplicate feeds: {after!r}"
    machine.succeed(
        feeds_sql
        % "UPDATE feeds SET title = 'Changed in UI' WHERE feed_url = 'https://feeds.test.local/declared.xml'"
    )
    machine.systemctl("restart miniflux-feeds-setup.service")
    retitle = machine.succeed(
        feeds_sql % "SELECT title FROM feeds WHERE feed_url = 'https://feeds.test.local/declared.xml'"
    ).strip()
    assert retitle == "Declared Feed, it's quoted", f"declared title not re-applied, got: {retitle!r}"

    # 7. The local-auth switch (services.miniflux.disableLocalAuth), read on
    #    the page and the API of each node. `machine` above proved the other
    #    side of both "iff": OIDC on and the option unset prints no variable,
    #    renders the form and signs in with the password.
    #
    # 7a. SSO-only: the option under OIDC reaches the unit, and the reader
    #     has no password left (miniflux 2.3.6: the template drops the form,
    #     the API middleware answers 401 to every Basic password).
    ssoonly.wait_for_unit("miniflux.service", timeout=180)
    ssoonly.wait_for_open_port(${toString minifluxPort}, timeout=120)
    sso_health = ssoonly.succeed(
      "curl -sf http://127.0.0.1:${toString minifluxPort}/healthcheck"
    )
    assert sso_health.strip() == "OK", f"/healthcheck must answer OK on the SSO-only node, got: {sso_health!r}"
    sso_unit = ssoonly.succeed("systemctl cat miniflux")
    assert "DISABLE_LOCAL_AUTH=1" in sso_unit, (
        "disableLocalAuth under OIDC must reach the unit as DISABLE_LOCAL_AUTH=1: "
        "without it the flip is a no-op"
    )
    assert "OAUTH2_PROVIDER=oidc" in sso_unit, "the SSO-only node keeps the OIDC wiring"
    sso_page = ssoonly.succeed("curl -sf http://127.0.0.1:${toString minifluxPort}/")
    assert 'name="password"' not in sso_page, (
        "the SSO-only page must not render the password form"
    )
    assert "/oauth2/oidc/redirect" in sso_page, (
        "the SSO-only page must keep the Pocket ID link: without it the flip is a lockout"
    )
    sso_code = ssoonly.succeed(
      "curl -s -o /dev/null -w '%{http_code}' -u '${adminUser}:${adminPassword}' http://127.0.0.1:${toString minifluxPort}/v1/me"
    ).strip()
    assert sso_code == "401", (
        f"the API must refuse the password on the SSO-only node, got HTTP {sso_code}"
    )
    # grep -c reads to EOF (a `| grep -q` under pipefail can lose a match
    # to SIGPIPE); the line is the refusal's own record in the journal.
    refused = ssoonly.succeed(
      "journalctl -u miniflux --no-pager | grep -c 'Blocking Basic HTTP Authentication attempt, local auth is disabled'"
    ).strip()
    assert int(refused) >= 1, "the refused password must leave its journal line on the SSO-only node"

    # 7b. The option where the Pocket ID stack is off: nothing renders it
    #     (miniflux would exit at start), so the unit boots and the password
    #     is still the way in.
    nooidc.wait_for_unit("miniflux.service", timeout=180)
    nooidc.wait_for_open_port(${toString minifluxPort}, timeout=120)
    nooidc_health = nooidc.succeed(
      "curl -sf http://127.0.0.1:${toString minifluxPort}/healthcheck"
    )
    assert nooidc_health.strip() == "OK", f"/healthcheck must answer OK without OIDC, got: {nooidc_health!r}"
    nooidc_unit = nooidc.succeed("systemctl cat miniflux")
    assert "DISABLE_LOCAL_AUTH" not in nooidc_unit, (
        "disableLocalAuth without the OIDC stack must stay inert: miniflux "
        "refuses to start with DISABLE_LOCAL_AUTH=1 and no other "
        "authentication source"
    )
    assert "OAUTH2_" not in nooidc_unit, "no OAUTH2_* may render where the Pocket ID stack is off"
    assert "LoadCredential=" not in nooidc_unit, "no credential bind where the Pocket ID stack is off"
    nooidc_page = nooidc.succeed("curl -sf http://127.0.0.1:${toString minifluxPort}/")
    assert 'name="password"' in nooidc_page, "without OIDC the password form must render"
    assert "/oauth2/oidc/redirect" not in nooidc_page, "no Pocket ID link without the Pocket ID stack"
    nooidc_me = nooidc.succeed(
      "curl -sf -u '${adminUser}:${adminPassword}' http://127.0.0.1:${toString minifluxPort}/v1/me"
    )
    assert '"username"' in nooidc_me, f"the password must still sign in without OIDC, got: {nooidc_me!r}"
  '';
}
