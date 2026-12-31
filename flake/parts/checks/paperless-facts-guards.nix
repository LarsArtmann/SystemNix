# Eval guards for paperless-facts (services.paperless-facts, 2026-12-19).
#
# WHY: three units hand one token file and one state directory between them,
# and no eval sees a flag renamed in the locked package. Both checks read the
# HOST config (never a drifted copy), following the dnsblockd-guards pattern.
#
#   paperless-facts-units: the API is a notify service with a watchdog on
#     the registry port over the ledger of its own state dir; the sync unit
#     takes the token the mint writes, resumes, and binds the roster; the
#     mint stays active and keeps its runtime directory; the vHost is
#     protected, the subdomain resolves locally, and the door a person
#     uses opens: the vHost's root redirects to the text census, a Gatus
#     check proves it through the vHost, and the tile leads there.
#
#   paperless-facts-cli: the locked package's binary names the three verbs
#     and the flags the units pass.
{ inputs, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      system,
      ...
    }:
    lib.mkIf (system == "x86_64-linux") {
      checks.paperless-facts-units =
        let
          host = inputs.self.nixosConfigurations.evo-x2.config;
          cfg = host.services.paperless-facts;
          svc = host.systemd.services;
          apiUnit = svc.paperless-facts;
          api = apiUnit.serviceConfig;
          apiEnv = apiUnit.environment;
          mint = svc."paperless-facts-token".serviceConfig;
          syncUnit = svc."paperless-facts-sync";
          sync = syncUnit.serviceConfig;
          timer = host.systemd.timers."paperless-facts-sync".timerConfig;
          entry = host.services.integration.paperless-facts;
          localSubdomains = (import ../../../platforms/common/dns-local.nix).localSubdomains;
          domain = host.networking.domain;
          # The rendered site the running Caddy loads, and the tile the
          # dashboard serves: the two surfaces a person meets.
          site = host.services.caddy.virtualHosts."paperless-facts.${domain}".extraConfig;
          doorUrl = "https://paperless-facts.${domain}/";
          door = lib.findFirst (c: c.url == doorUrl) null entry.checks;
          tile = lib.findFirst (t: t.name == "Paperless Facts") null host.services.papdashboard.extraTiles;

          stateDir = "/var/lib/paperless-facts";
          tokenFile = "/run/paperless-facts/token";
          rosterMount = "/run/paperless-facts-roster";
          syncLines = lib.concatStringsSep "\n" sync.ExecStart;
          apiWait = lib.head sync.ExecStartPre;

          pin =
            cond: msg:
            # The message is a shell word whatever it holds: a bare
            # `echo 'FAIL: ${msg}'` split on an apostrophe of the message
            # ("the sync unit's state directory") and the builder died on a
            # syntax error instead of the reason, on the one run that
            # needed it.
            lib.optionalString (!cond) ''
              printf '%s\n' ${lib.escapeShellArg "FAIL: ${msg}"} >&2
              exit 1
            '';
          pins =
            pin cfg.enable "paperless-facts is disabled on evo-x2: the facts of the Paperless corpus are no longer served"
            + pin (
              api.Type == "notify"
            ) "the API unit must be Type=notify (the go-appkit spine sends READY=1 after the listener is up)"
            +
              pin (toString api.WatchdogSec == "30s")
                "the API unit lost its WatchdogSec=30s (the spine pings at half the interval; without it a wedged daemon stays green)"
            + pin (
              api.User == "paperless-facts"
            ) "the API unit must run as the service user (the only owner of the state directory)"
            +
              pin (apiEnv.APP_ADDR or null == "127.0.0.1:${toString cfg.port}")
                "the API no longer binds 127.0.0.1 on its registry port: it is either not loopback-only or off the port the vHost proxies to"
            + pin (
              apiEnv.APP_LEDGER or null == "${stateDir}/ledger.jsonl"
            ) "the API no longer serves the ledger of the sync unit's state directory"
            + pin (
              host.services.catalog.paperless-facts.port == cfg.port
            ) "the catalog entry and the service disagree on the port"
            + pin (
              lib.length sync.ExecStart == 2
            ) "the sync unit must run exactly two steps: snapshot, then sweep"
            + pin (lib.hasInfix "--token-file ${tokenFile}" syncLines) "the snapshot no longer reads the token the mint writes"
            + pin (lib.hasInfix "--state ${stateDir}" (builtins.head sync.ExecStart)) "the snapshot no longer writes into the service's state directory"
            + pin (lib.hasInfix "--resume" (builtins.elemAt sync.ExecStart 1)) "the sweep lost --resume: every hourly run would read all several thousand documents again"
            + pin (lib.hasInfix "--roster ${rosterMount}" syncLines) "the sweep no longer reads the company master data bound into the unit"
            +
              pin (lib.length sync.ExecStartPre == 2)
                "the sync unit must wait for Paperless and check the roster before it reads (two ExecStartPre scripts)"
            + pin (
              sync.BindReadOnlyPaths == [ "${cfg.roster}:${rosterMount}" ]
            ) "the sync unit no longer binds the master data read-only at the mount the sweep reads"
            + pin (lib.elem "paperless-facts-token.service" syncUnit.requires) "the sync unit no longer requires the token mint: a run before the mint reads no token"
            + pin (
              mint.RemainAfterExit == true
            ) "the token mint must stay active after it ran (a pull into an inactive oneshot runs it again)"
            +
              pin (mint.RuntimeDirectoryPreserve == true)
                "the token mint must preserve its runtime directory (without this a deactivation deletes the token)"
            + pin (
              timer.Persistent == true
            ) "the sync timer must be Persistent: a run missed over a downtime catches up at the next boot"
            + pin (
              entry.subdomain == "paperless-facts"
            ) "the registry entry lost its subdomain: no vHost, no DNS name"
            + pin (
              entry.vHost.layer == "protected"
            ) "the vHost must stay protected (the API has no sign-in of its own and shows the owner's invoices)"
            + pin (entry.homepage != null) "the registry entry lost its dashboard tile"
            + pin (lib.elem "paperless-facts" localSubdomains) "paperless-facts is missing from the local subdomains: dnsblockd cannot resolve the vHost"
            # The door (2026-12-31): the API has no page at / by upstream
            # design, so the edge sends the root to the text census, and the
            # tile, a typed URL and one Gatus check all go through it.
            +
              pin (entry.vHost.rootRedirect == "/api/census?format=text")
                "the vHost root no longer redirects to the text census: the dashboard tile and a typed URL end in the 404 of the service"
            + pin (lib.hasInfix ''redir @rootRedirect "/api/census?format=text" 302'' site) "the rendered vHost carries no redirect of its root to the text census: the link of the tile is a dead end again"
            +
              pin
                (
                  door != null
                  && builtins.elem "[STATUS] == 200" door.conditions
                  && builtins.elem "[BODY] == pat(*Documents:*)" door.conditions
                )
                "no Gatus check opens the door a person uses through the vHost (the root, 200, the census text): a closed door is seen by nobody"
            + pin (
              tile != null
              && (tile.href == "https://paperless-facts.${domain}" || lib.hasPrefix doorUrl tile.href)
            ) "the dashboard tile no longer leads to the vHost of the service: it misses the root redirect";
        in
        pkgs.runCommand "paperless-facts-units" { inherit apiWait; } ''
          ${pins}
          # The wait script probes /api/documents/, whose anonymous answer is
          # 401 once the API is up. /api/ answers 302 to its schema page: the
          # first live sync waited 180 s on a 302 it never accepted.
          grep -q '/api/documents/' "$apiWait" || { echo 'FAIL: the wait script no longer probes /api/documents/ (a /api/ probe answers 302 and times out)' >&2; exit 1; }
          grep -q '200 | 401 | 403' "$apiWait" || { echo 'FAIL: the wait script no longer accepts the anonymous answers of a live API' >&2; exit 1; }
          touch $out
        '';

      checks.paperless-facts-cli =
        let
          package = inputs.self.nixosConfigurations.evo-x2.config.services.paperless-facts.package;
          bin = "${package}/bin/paperless-facts";
        in
        pkgs.runCommand "paperless-facts-cli" { } ''
          fail() { echo "FAIL: $*" >&2; exit 1; }
          "${bin}" --help 2>&1 | grep -qw serve || fail "the locked package has no serve verb (the API unit cannot start)"
          "${bin}" snapshot --help 2>&1 | grep -q -- '--token-file' || fail "snapshot lost --token-file (the sync unit passes it)"
          "${bin}" snapshot --help 2>&1 | grep -q -- '--state' || fail "snapshot lost --state (the sync unit passes it)"
          "${bin}" sweep --help 2>&1 | grep -q -- '--resume' || fail "sweep lost --resume (the sync unit passes it)"
          "${bin}" sweep --help 2>&1 | grep -q -- '--roster' || fail "sweep lost --roster (the sync unit passes it)"
          "${bin}" sweep --help 2>&1 | grep -q -- '--state' || fail "sweep lost --state (the sync unit passes it)"
          touch $out
        '';
    };
}
