# Runbook: docs/services/knowledge-graph.md
#
# knowledge-graph — static web view of github:LarsArtmann/knowledge-graph
# at knowledge.<domain>.
#
# There is NO daemon, port, state directory or sync unit: the site is a Nix
# store path (pkgs/knowledge-graph-site.nix builds dotgen + the Observable
# Framework site from the locked flake rev) that Caddy serves read-only via
# file_server. Content therefore updates only through push → lock float →
# deploy, which is the point: every served byte is reproducible from the
# commit the generation names.
#
#   - Layer 2 PROTECTED (oauth2-proxy forward-auth for external clients,
#     LAN bypass) — the graph carries family birth dates and addresses, so
#     it gets the same posture as every other private home.lan surface.
#   - No `unit` and not `monitored`: nothing runs, so system-health has no
#     unit to watch; the Gatus checks own liveness.
#   - The dotgen/search CLIs ride the same flake input onto PATH
#     (lib/lars-packages.nix).
{ inputs, ... }:
{
  flake.nixosModules.knowledge-graph =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.knowledge-graph;
      domain = config.networking.domain;
      # The tile shows the mark the site itself declares (Observable's
      # favicon, observable/src/observable.png), so tab and tile agree.
      tileIcon = "knowledge-graph.png";
    in
    {
      options.services.knowledge-graph = {
        enable = lib.mkEnableOption "Knowledge Graph static web view (knowledge.<domain>)";

        package = lib.mkOption {
          type = lib.types.package;
          default = pkgs.callPackage ../../../pkgs/knowledge-graph-site.nix {
            src = inputs.knowledge-graph;
            dotgen = inputs.knowledge-graph.packages.${pkgs.stdenv.hostPlatform.system}.dotgen;
          };
          defaultText = lib.literalExpression "pkgs.callPackage ./pkgs/knowledge-graph-site.nix (locked knowledge-graph input)";
          description = "Site derivation: the directory Caddy serves (Observable Framework build of the dotgen artifact)";
        };
      };

      config = lib.mkIf cfg.enable {
        networking.hosts = lib.optionalAttrs (options ? networking.local.lanIP) {
          ${config.networking.local.lanIP} = [ "knowledge.${domain}" ];
        };

        # Service-integration registry entry: ONE declaration fans out to
        # the Caddy vHost (Layer 2 protected, STATIC root — no port, no
        # daemon), the Gatus checks and the dashboard tile. No backup (a
        # store path), no OTel (no process), no OIDC (Layer 2 owns auth).
        # Platform catalog row (the registry mirror that outlives
        # dns-local.nix): informational, no port — nothing listens.
        services.catalog = lib.optionalAttrs (options ? services.catalog) {
          knowledge-graph = {
            subdomain = "knowledge";
            port = null;
            description = "knowledge-graph — static web view of the JSON-LD knowledge graph (Layer 2 protected file_server, no daemon)";
            healthPath = "/";
          };
        };

        services.integration = lib.optionalAttrs (options ? services.integration) {
          knowledge-graph = {
            subdomain = "knowledge";
            vHost.layer = "protected";
            vHost.root = toString cfg.package;
            # No port: static file_server, so the check is an ABSOLUTE URL
            # exercising the real path (dnsblockd TLS + caddy + LAN bypass
            # + the store root). The title is pinned by the build (the
            # index page rendered); an empty graph cannot get here because
            # dotgen refuses to produce one.
            checks = [
              {
                name = "Knowledge Graph";
                group = "Development";
                url = "https://knowledge.${domain}/";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*<title>Knowledge Graph</title>*)"
                  "[RESPONSE_TIME] < 2000"
                ];
                alert = "Knowledge Graph page failed: knowledge.${domain} did not answer 200 with the Knowledge Graph title within 2 s. Nothing runs for this site (Caddy serves a Nix store path read-only), so there is no unit to restart: read the chain in front of it. This module pins the name in /etc/hosts (nsswitch reads files before dns), so a dnsblockd restart no longer fails this check: its two pages before the pin (2026-12-16 20:56 and 2026-12-21 11:20) came from resolver outages of 24 and 19 minutes, which the DNS family pages for. What pages now: (1) A host storm of memory or IO pressure that makes the page slower than 2 s (2026-12-15 16:48, beside Memory Pressure; not established). (2) Caddy or the site's store path, not seen yet. (3) A stale pin, if the LAN address of this host moved. Two reads separate them: getent hosts knowledge.${domain} (an address Caddy does not serve on: the pin, in this module), then curl -s -o /dev/null -w '%{http_code}' https://knowledge.${domain}/ (200: the site is up and the page was a transient of the storm; anything else: Caddy or the root, journalctl -u caddy --since -30m)";
              }
            ];
            homepage = {
              name = "Knowledge Graph";
              group = "Utilities";
              description = "JSON-LD knowledge graph of people, organizations and places";
              icon = tileIcon;
              iconFile = "${inputs.knowledge-graph}/observable/src/observable.png";
            };
          };
        };
      };
    };
}
