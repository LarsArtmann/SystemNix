# Runbook: docs/services/gatus.md
# Gatus health check monitoring with Discord alerts and endpoints
_: {
  flake.nixosModules.gatus-config =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.gatus-config;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        onFailureP0
        serviceTypes
        mkHttpCheck
        mkSecretCheck
        mkOidcGate
        discordAlert
        ports
        ;

      nodePort = config.services.prometheus.exporters.node.port;
      broadwellAddress = (import ../../../platforms/common/dns-local.nix).hostRecords.broadwell;

      checkGatusEnv = mkSecretCheck pkgs {
        name = "gatus-env";
        secretPath = config.sops.templates."gatus-env".path;
        message = "gatus: environment file is missing or empty (${
          config.sops.templates."gatus-env".path
        }) — Discord alerting will fail";
      };

      # Smart alerting: append a PapDashboard ingest alert (type "custom") to
      # every endpoint when the hub is enabled. Gatus' provider default-alert
      # only fills thresholds for endpoints that DECLARE an alert of that
      # type — without this pass, nothing would reach /api/ingest.
      papIngestEnabled = config.services.papdashboard.enable or false;

      # T-007 (2026-10-24): when the alert relay gate is enabled, gatus'
      # Discord provider posts to the LOCAL relay instead of Discord
      # directly. The relay re-posts to the real webhook (from the same
      # gatus-env secret) applying boot-grace / SEV1-mute / flap-collapse /
      # re-arm-guard shaping. Provider-level URL, NOT part of gatus' alert
      # checksum — switching over does NOT wipe persisted triggered-alert
      # state (no re-fire storm at deploy).
      relayEnabled = config.services.gatus-alert-relay.enable or false;
      relayPort = config.services.gatus-alert-relay.port or ports.gatusAlertRelay;
      infraHealthEnabled = config.services.infra-health.enable or false;
      discordWebhookUrl =
        if relayEnabled then "http://127.0.0.1:${toString relayPort}/hook" else "$DISCORD_WEBHOOK_URL";

      withPapIngest =
        ep:
        let
          existing = ep.alerts or [ ];
          withDescription = lib.findFirst (a: a ? description) null existing;
        in
        ep
        // {
          alerts = existing ++ [
            (
              {
                type = "custom";
              }
              // lib.optionalAttrs (withDescription != null) {
                inherit (withDescription) description;
              }
              # A described alert that waits out scrapes of its own (the
              # hot-db mount checks, 2026-12-17) pages here on the same
              # scrape, not on the provider default.
              // lib.optionalAttrs (withDescription != null && withDescription ? failure-threshold) {
                inherit (withDescription) failure-threshold;
              }
            )
          ];
        };

      # Public open-source project websites (Firebase Hosting), mirrored from
      # /home/lars/projects/domains/lars.software.tf — keep in sync when a site
      # is added there. Probed from evo-x2, so each check verifies the full
      # external chain: public DNS → Firebase CDN → site content. This catches
      # outages the LAN-only checks cannot see (unclaimed web.app targets,
      # missing DNS records, broken deploys).
      #
      # REMOVED 2026-09-02 (72h log review): three endpoints were permanently
      # dead and each burned ~324 failure events/day in gatus alerts:
      #   - cmdguard.lars.software      — TLS cert mismatch (serves the
      #     *.firebaseapp.com cert; Firebase custom-domain binding is gone)
      #   - go-output.lars.software     — HTTP 404 (Firebase site deleted or
      #     web.app target unclaimed)
      #   - md-go-validator.lars.software — NXDOMAIN (DNS record removed in
      #     lars.software.tf but never removed here)
      # Re-add an endpoint only after `https://<host>/` returns 200 with real
      # content again (verify the DNS record AND the Firebase hosting target).
      ossWebsites = [
        "lars.software"
        "www.lars.software"
        "status.lars.software" # Better Stack status page (CNAME → statuspage.betteruptime.com)
        "gogenfilter.lars.software"
        "gogenfilter.larsartmann.com" # alias CNAME from larsartmann.com.tf
        "atomicwrite.lars.software"
        "go-atomic-write.lars.software" # alias of atomicwrite.lars.software
        "go-workflow-auditlog.lars.software"
        "filewatcher.lars.software"
        "errorfamily.lars.software"
        "art-dupl.lars.software"
        "do-auditlog.lars.software"
        "dynamicmarkdown.lars.software"
        "templcomponents.lars.software"
        "branded-id.lars.software"
        "emeet-pixyd.lars.software"
        "cleanwizard.lars.software"
      ];

      mkWebsiteCheck =
        host:
        mkHttpCheck {
          name = host;
          group = "Open Source Websites";
          url = "https://${host}/";
          interval = "5m";
          conditions = [
            "[STATUS] == 200"
            "[RESPONSE_TIME] < 2000"
            # Firebase serves an HTML error page even for 404s, so STATUS is the
            # hard gate; this confirms real site content (docs/SPA shell) came back.
            "[BODY] == pat(*<html*)"
          ];
          alerts = discordAlert "${host} down — public website unreachable (DNS, Firebase Hosting, or certificate issue)";
        };

      inherit (config.networking) domain;

      # rpi3-dns, the DNS failover peer behind the .53 virtual IP (2026-12-07).
      # Probed from evo-x2 over the LAN, never loopback: the Pi cannot run a
      # collector, so this check is the OUT-OF-BAND liveness signal — the
      # SigNoz rules for the Pi (rpi3_node_*, _signoz-alerts.nix) die with
      # ClickHouse/the collector, this one does not. The body assertion is the
      # exporter's own identity line, so an HTTP 200 from anything else (a
      # block page, a proxy) cannot pass. Gated on the option: a host without
      # networking.local (VM tests) declares no Pi and gets no check.
      dnsFailoverChecks = lib.optionals ((config.networking.local.piIP or null) != null) [
        (mkHttpCheck {
          name = "RPi3 DNS Failover Node";
          group = "DNS Failover";
          url = "http://${config.networking.local.piIP}:${toString ports.signoz-node-exporter}/metrics";
          interval = "2m";
          conditions = [
            "[STATUS] == 200"
            "[BODY] == pat(*node_boot_time_seconds*)"
            "[RESPONSE_TIME] < 3000"
          ];
          # No quote or backslash may appear in an alert description (gatus
          # refuses the WHOLE config; 2026-09-29 crash-loop). The Pi has reset
          # at least four times with no known cause — PSU suspected — so a bare
          # unreachable reads power first, exporter second.
          alerts = discordAlert "rpi3-dns unreachable from evo-x2 — the DNS failover peer behind the .53 virtual IP is gone (host down, off the LAN, or its node_exporter died). keepalived leaves evo-x2 MASTER, so nothing breaks yet: the household loses DNS redundancy and the next evo-x2 outage takes resolution down. Check: ping 192.168.1.151, ssh root@192.168.1.151 systemctl status prometheus-node-exporter, and the Pi power history.";
        })
      ];

      # NetBird control plane on the pbx VPS (pbx-artmann repo,
      # hosts/pbx/netbird.nix) — the self-hosted mesh VPN this LAN's remote
      # access depends on. All four surfaces ride public DNS + LE certs, so
      # each check proves the full external chain from evo-x2. Healthy-state
      # statuses are NON-obvious and pinned by live probes (2026-10-02):
      #   - /api/peers answers 401 when the management gRPC-gateway is UP
      #     and evaluating auth (502 = backend dead). 200 would mean an auth
      #     bypass; 404 means the gateway route vanished.
      #   - relay / answers 404 from the relay PROCESS for non-upgrade GETs
      #     (it speaks rels:// websockets, not HTTP). 502 = relay service
      #     dead behind nginx; 200 = the vhost fell back to the default
      #     server (cert/SNI mismatch class).
      # DNS dependency: netbird/relay.larsartmann.cloud only resolve on this
      # host via dns-local.nix cloudPublicRecords (the authoritative alias
      # zone otherwise NXDOMAINs them) — same repo, same switch, deployed
      # atomically with these checks. STUN UDP 3479 is deliberately NOT
      # checked: gatus udp:// dials without a handshake, so a closed port
      # still reads CONNECTED — phantom-green (2026-08-22 doctrine); an
      # honest STUN binding probe needs a STUN client, not a dial.
      netbirdControlPlaneChecks = [
        (mkHttpCheck {
          name = "NetBird Dashboard";
          group = "NetBird Control Plane";
          url = "https://netbird.larsartmann.cloud/";
          interval = "5m";
          conditions = [
            "[STATUS] == 200"
            "[RESPONSE_TIME] < 2000"
            "[BODY] == pat(*<html*)"
            "[CERTIFICATE_EXPIRATION] > 168h"
          ];
          alerts = discordAlert "NetBird dashboard down — remote-access control plane unreachable from the LAN (DNS alias-zone shadow, pbx nginx, or LE cert broken; pbx-artmann hosts/pbx/netbird.nix)";
        })
        (mkHttpCheck {
          name = "NetBird Management API";
          group = "NetBird Control Plane";
          url = "https://netbird.larsartmann.cloud/api/peers";
          interval = "5m";
          conditions = [
            "[STATUS] == 401"
            "[RESPONSE_TIME] < 2000"
          ];
          alerts = discordAlert "NetBird management API not answering 401 — the gRPC-gateway is dead or unreachable (502 = unit down; anything-but-401 also fires when auth itself broke). Peers cannot re-connect or enroll while this is down";
        })
        (mkHttpCheck {
          name = "NetBird Dex IdP";
          group = "NetBird Control Plane";
          url = "https://netbird.larsartmann.cloud/dex/healthz";
          interval = "5m";
          conditions = [
            "[STATUS] == 200"
            "[RESPONSE_TIME] < 2000"
          ];
          alerts = discordAlert "NetBird dex healthz failing — dashboard LOGINS are dead (peers keep working on setup keys; dex serves /dex under the netbird vhost on pbx)";
        })
        (mkHttpCheck {
          name = "NetBird Relay";
          group = "NetBird Control Plane";
          url = "https://relay.larsartmann.cloud/";
          interval = "5m";
          conditions = [
            "[STATUS] == 404"
            "[RESPONSE_TIME] < 2000"
            "[CERTIFICATE_EXPIRATION] > 168h"
          ];
          alerts = discordAlert "NetBird relay not answering 404 — relay fallback path for NAT-ed peers is dead (502 = relay unit down behind nginx; 200 = vhost/SNI fell back to the default server). Direct P2P still works; LTE/CGNAT peers lose connectivity";
        })
      ];

      # Mail stack on the pbx VPS (pbx-artmann hosts/pbx/mail.nix: upstream
      # nix-email Stalwart behind nginx-ACME manual-mode certs; MX for
      # larsartmann.cloud is 10 mail.artmann.tech). BOTH CHECKS ARE
      # RED-UNTIL-LIVE BY DESIGN — this pair is the mail-go-live tracker
      # (pbx-artmann docs/runbooks/mail-go-live.md §8), added the moment
      # its §4 DNS half landed (live-verified 2026-10-02: MX + null SPF +
      # DMARC p=reject on larsartmann.cloud all resolve via 1.1.1.1).
      # Live probe 2026-10-02 from evo-x2: :25/:465/:587/:993 all
      # connection-REFUSED, :143 filtered — Hetzner's per-account
      # mail-port block (runbook §1, owner limit request pending) and the
      # listener-exposure step both still stand; the checks flip green
      # exactly when the go-live completes. Do NOT delete a red mail
      # check to clean the dashboard (the 2026-09-02 ossWebsites removal
      # doctrine covers PERMANENTLY dead targets only) and do NOT wire
      # discordAlert until the day both checks first read green — a
      # permanently-red endpoint burns Discord failure events around the
      # clock (same doctrine). Schemes verified against gatus 5.37
      # source, not the README alone: starttls:// runs a real SMTP
      # STARTTLS dialogue, tls:// is implicit TLS, and both populate
      # [CERTIFICATE_EXPIRATION].
      mailChecks = [
        (mkHttpCheck {
          name = "Mail MX STARTTLS";
          group = "Mail";
          url = "starttls://mail.artmann.tech:25";
          interval = "5m";
          conditions = [
            "[CONNECTED] == true"
            "[CERTIFICATE_EXPIRATION] > 720h"
          ];
        })
        (mkHttpCheck {
          name = "Mail IMAPS";
          group = "Mail";
          url = "tls://mail.artmann.tech:993";
          interval = "5m";
          conditions = [
            "[CONNECTED] == true"
            "[CERTIFICATE_EXPIRATION] > 720h"
          ];
        })
      ];

      # Onprem host reachability (CV TODO row 225, harvested 2026-09-30):
      # the host at 192.168.1.100 went L2-absent 2026-09-29 and NOTHING
      # paged — the outage only surfaced as 90+ accumulating blocked-
      # predicate readings in CV's task queue. TCP-22 is the same
      # reachability predicate CV's scripts/host-reachable.sh dials (gatus
      # icmp would need raw sockets; SSH-port reachability is the owner's
      # declared signal). Doctrine (same as mailChecks above): the host is
      # KNOWN-RED right now, so NO discordAlert is wired yet — a
      # permanently-red endpoint burns Discord failure events around the
      # clock. The check still reaches PapDashboard via the ingest pass
      # (dashboard-visible, not page-loud). Wire
      #   alerts = discordAlert "onprem nixos-0 unreachable over SSH — host down/off (power, cable, switch port). Check: router ARP table, switch port LEDs, smart-plug power.";
      # only after this check first reads green, so a FUTURE outage pages.
      onpremChecks = [
        (mkHttpCheck {
          name = "onprem nixos-0 SSH";
          group = "Infrastructure";
          url = "tcp://192.168.1.100:22";
          interval = "5m";
          conditions = [ "[CONNECTED] == true" ];
        })
      ];

      # broadwell (the laptop at `hostRecords.broadwell`) is evo-x2's off-box watchdog
      # and its second CI runner (2026-12-28): while it is away nothing pages
      # for evo-x2 and its runner takes no job, so its absence is worth a page.
      # The text names the deliberate case (the owner shut the laptop) beside
      # the real ones; three failures at a two-minute interval page after about
      # six minutes.
      broadwellChecks = [
        (mkHttpCheck {
          name = "broadwell SSH";
          group = "Infrastructure";
          url = "tcp://${broadwellAddress}:22";
          interval = "2m";
          conditions = [ "[CONNECTED] == true" ];
          alerts = discordAlert "broadwell (${broadwellAddress}) does not answer on its SSH port: it is off, asleep or off the LAN. While it is away nothing watches evo-x2 (the off-box watchdog pages from there) and its runner takes no CI job. Expected when the laptop was shut down by hand; otherwise check its power, its cable and whether it answers a ping at 192.168.1.47.";
        })
      ];

      # CV reply-funnel health (2026-11-11 centralized-email endgame):
      # /health is the go-health projection where a FAIL row 503s — the
      # replyloop Poller's HealthCheck now reports BOTH a wedged ticker
      # AND consecutive failed polls (the silent-401 class: attempts kept
      # firing while every JMAP read failed, invisible to liveness). Not
      # doctrine-violating on purpose: cv-server health currently reads
      # warn (the Resend-down row warns, and warn stays 200), but the
      # KNOWN-RED alert doctrine above still applies — the check ships
      # WITHOUT discordAlert until it has read green in prod; then wire
      #   alerts = discordAlert "CV /health carries a FAIL row — the reply funnel (poller/store) or a monitored resource is broken. Check: curl -s http://localhost:${toString ports.cv}/health | jq -r '.checks[] | select(.status != \"pass\") | [.name, .status, .detail]'; journalctl -u cv-server -n 50 — the poller failure names its JMAP error; credential fixes: sops cv.yaml → CV_PIPELINE_MAILBOX_PASSWORD.";
      cvChecks = [
        (mkHttpCheck {
          name = "CV Server Health";
          group = "CV";
          url = "http://localhost:${toString ports.cv}/health";
          interval = "5m";
          conditions = [ "[STATUS] == 200" ];
        })
      ];

      # Native OIDC via Pocket ID (Layer 1 SSO). Provision-only: evo-x2 always
      # runs pocket-id-config.provision, which writes the client secret to the
      # file below. systemd LoadCredential reads it as root (DynamicUser means the
      # gatus user does not exist to own files directly) and exposes the value to
      # the service via $CREDENTIALS_DIRECTORY, where the oidc env writer copies it
      # into an env file that gatus consumes via config.yaml $VAR interpolation.
      enableOidc =
        (config.services.pocket-id-config.enable or false)
        && (config.services.pocket-id-config.provision.enable or false);
      clientSecretPath = "${config.services.pocket-id.dataDir}/client-secrets/gatus";

      gatusOidcEnv = pkgs.writeShellApplication {
        name = "gatus-oidc-env";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          set -eu
          out="''${RUNTIME_DIRECTORY:-/run/gatus}/oidc.env"
          if [ -n "''${CREDENTIALS_DIRECTORY:-}" ] && [ -f "''${CREDENTIALS_DIRECTORY}/gatus-oidc-secret" ]; then
            printf 'GATUS_OIDC_CLIENT_SECRET=%s\n' "$(cat "''${CREDENTIALS_DIRECTORY}/gatus-oidc-secret")" > "$out"
            chmod 600 "$out"
          else
            : > "$out"
          fi
        '';
      };
    in
    {
      options.services.gatus-config = {
        enable = lib.mkEnableOption "Gatus health check monitoring with pre-configured endpoints";
        port = serviceTypes.servicePort ports.gatus "HTTP port for Gatus web interface";

        # Extension seam for services.integration registry fan-out. Endpoints
        # here ride the SAME withPapIngest pass as the built-in list —
        # appending to services.gatus.settings.endpoints directly from other
        # modules would bypass the PapDashboard ingest alert pass.
        extraEndpoints = lib.mkOption {
          type = lib.types.listOf lib.types.attrs;
          default = [ ];
          description = "Extra gatus endpoints appended after the built-in ones (pass mkHttpCheck-shaped attrsets)";
        };
      };

      config = lib.mkIf cfg.enable {
        # Gatus refuses `"` and `\` in alert descriptions — the whole config
        # fails to parse and the service crash-loops (2026-10-12 18:11: a
        # `\\x2d` inside an incident-history note took ALL monitoring down
        # for 70+ min, 400+ restarts, discovered by the eventcatalog Wave-1
        # verification battery). Eval-time guard over the FINAL merged
        # endpoint list (core + registry fan-out via extraEndpoints).
        assertions = [
          {
            assertion =
              let
                offenders = lib.filter (
                  ep:
                  lib.any (al: lib.hasInfix "\"" (al.description or "") || lib.hasInfix "\\" (al.description or "")) (
                    ep.alerts or [ ]
                  )
                ) config.services.gatus.settings.endpoints;
              in
              offenders == [ ];
            message = "gatus-alert-text-audit: alert description contains \" or \\ — Gatus crash-loops on config parse (2026-10-12 incident). Rewrite without backslashes/quotes: ${
              lib.concatMapStringsSep ", " (ep: ep.name or "?") (
                lib.filter (
                  ep:
                  lib.any (al: lib.hasInfix "\"" (al.description or "") || lib.hasInfix "\\" (al.description or "")) (
                    ep.alerts or [ ]
                  )
                ) config.services.gatus.settings.endpoints
              )
            }";
          }
          (
            let
              pairs = map (ep: "${ep.group or ""}/${ep.name or "?"}") config.services.gatus.settings.endpoints;
            in
            {
              assertion = builtins.length pairs == builtins.length (lib.lists.unique pairs);
              message = "gatus-endpoint-uniqueness: duplicate name+group pair — gatus PANICS on config parse ('name and group combination must be unique') and restart-loops with ALL monitoring down (2026-11-02 productivity_browser-history duplicate: 131 restarts before dedup; doc-counts counts endpoints, not collisions). Duplicates: ${
                lib.concatStringsSep ", " (
                  builtins.filter (p: lib.length (builtins.filter (q: q == p) pairs) > 1) (lib.lists.unique pairs)
                )
              }";
            }
          )
          (
            let
              # 2026-12-31: the kernel numbers the NVMe devices per boot
              # (the root was nvme1n1p6 until the boot of 2026-12-21 and is
              # nvme0n1p6 since), so a pattern that pins a device label on
              # a filesystem series matches nothing after the next flip and
              # passes vacuously: the root's early warning stayed green
              # from 89 to 98 percent used. A filesystem line is selected
              # by its mount_point.
              pinsDevice = c: lib.hasInfix "storage_collector_fs_" c && lib.hasInfix "{device=\"" c;
              offenders = lib.filter (
                ep: lib.any pinsDevice (ep.conditions or [ ])
              ) config.services.gatus.settings.endpoints;
            in
            {
              assertion = offenders == [ ];
              message = "gatus-fs-device-pin-audit: a filesystem-series pattern pins a device label, which the kernel renumbers per boot (the check then passes vacuously). Select the line by mount_point: ${
                lib.concatMapStringsSep ", " (ep: "${ep.group or ""}/${ep.name or "?"}") offenders
              }";
            }
          )
        ];
        services.gatus = {
          enable = true;
          environmentFile = config.sops.templates."gatus-env".path;
          settings = {
            web.port = cfg.port;
            # 2026-09-28: 67 checks × per-execution INFO lines = ~130k journal
            # lines/day of "Monitored ... success=true" noise. The log level is
            # set via the GATUS_LOG_LEVEL ENV VAR below — gatus 5.36 does NOT
            # read a logging.level yaml key (runtime-proven 23:10: the yaml
            # key left INFO lines printing AND a BOGUS value changed nothing;
            # the env var silenced them: 3 INFO lines → 0).
            storage = {
              type = "sqlite";
              path = "/var/lib/gatus/gatus.db";
              caching = true;
            };
            # Native OIDC (Layer 1 SSO) via Pocket ID. Empty when OIDC is off.
            # allowed-subjects omitted: single-admin IdP, so any authenticated user
            # (= the admin) may view the dashboard.
            security = lib.optionalAttrs enableOidc {
              oidc = {
                issuer-url = "https://auth.${domain}";
                client-id = "gatus";
                client-secret = "$GATUS_OIDC_CLIENT_SECRET";
                redirect-url = "https://status.${domain}/authorization-code/callback";
                scopes = [
                  "openid"
                  "profile"
                  "email"
                ];
              };
            };
            ui = {
              title = "evo-x2 Status";
              header = "System Status";
              logo = "https://raw.githubusercontent.com/walkxcode/dashboard-icons/main/png/gatus.png";
              link = "https://dash.${domain}";
              dark-mode = true;
              default-sort-by = "group";
              buttons = [
                {
                  name = "Dashboard";
                  link = "https://dash.${domain}";
                }
                {
                  name = "Forgejo";
                  link = "https://forgejo.${domain}";
                }
                {
                  name = "SigNoz";
                  link = "https://signoz.${domain}";
                }
                {
                  name = "Logs";
                  link = "https://logs.${domain}";
                }
              ];
            };
            # Smart-alerting fast path #2: every endpoint ALSO POSTs its
            # trigger/resolve transitions into PapDashboard (localhost ingest,
            # Bearer-key auth via $PAPDASHBOARD_INGEST_KEY from gatus-env).
            # The raw Discord path above stays untouched — PapDashboard death
            # never silences raw alerts. Placeholders remap the state marker to
            # PapDashboard's event types (alert.triggered / alert.resolved).
            # Key is OMITTED (not emptied) when papdashboard is off — gatus
            # validates a present-but-empty custom provider as ErrURLNotSet.
            alerting = {
              discord = {
                webhook-url = discordWebhookUrl;
                default-alert = {
                  failure-threshold = 3;
                  success-threshold = 2;
                  send-on-resolved = true;
                };
              };
            }
            // lib.optionalAttrs (config.services.papdashboard.enable or false) {
              custom = {
                url = "http://localhost:${toString ports.papdashboard}/api/ingest";
                # MUST be uppercase: Go's ServeMux matches method tokens
                # CASE-SENSITIVELY (RFC 9110). gatus passes this through
                # verbatim — lowercase "post" 405s against POST-registered
                # routes (live-verified 2026-08-18: 'post'→405, 'POST'→422
                # validation; 1076+ ingests lost to this one character).
                method = "POST";
                headers = {
                  Content-Type = "application/json";
                  Authorization = "Bearer $PAPDASHBOARD_INGEST_KEY";
                };
                placeholders = {
                  ALERT_TRIGGERED_OR_RESOLVED = {
                    TRIGGERED = "triggered";
                    RESOLVED = "resolved";
                  };
                };
                # Body shape verified against the live /api/ingest schema
                # (huma requires aggregateId + metadata.{correlationId,causationId}).
                body = ''{"type":"alert.[ALERT_TRIGGERED_OR_RESOLVED]","aggregateId":"gatus-[ENDPOINT_NAME]","payload":{"severity":"error","title":"[ENDPOINT_NAME]","body":"[ALERT_DESCRIPTION] — errors: [RESULT_ERRORS]","sourceApp":"gatus"},"metadata":{"correlationId":"gatus","causationId":"gatus","userId":"","sourceApp":"gatus"}}'';
                default-alert = {
                  failure-threshold = 3;
                  success-threshold = 2;
                  send-on-resolved = true;
                };
              };
            };
            endpoints = (if papIngestEnabled then map withPapIngest else lib.id) (
              [
                (mkHttpCheck {
                  name = "Caddy";
                  group = "Infrastructure";
                  url = "http://127.0.0.1:${toString ports.caddy-metrics}/metrics";
                  alerts = discordAlert "Caddy down or its loopback metrics listener (:2019) not answering. If the home.lan sites still load, only the listener is broken and no caddy metrics reach SigNoz; if nothing loads, every service is unreachable. Check: journalctl -u caddy, then docs/runbooks/monitoring-runbook.md";
                })
                (mkHttpCheck {
                  name = "Pocket ID";
                  group = "Infrastructure";
                  url = "http://localhost:${toString config.services.pocket-id-config.port}/healthz";
                  conditions = [
                    "[STATUS] == 204"
                    "[RESPONSE_TIME] < 500"
                  ];
                  alerts = discordAlert "Pocket ID down — SSO broken, no service login works";
                })
                (mkHttpCheck {
                  # Pocket ID's mail path (2026-12-26): it sends straight to
                  # Resend on :465, outside the relay, so the relay's bounce
                  # rule never sees its failures. The pocket-id-mail-failures
                  # collector owns the lines (line-anchored, phantom-green
                  # doctrine): a send failure inside the last hour fails the
                  # check, and so does a collector that stopped writing.
                  name = "Pocket ID Mail";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nnode_pocket_id_mail_scrape_errors 0\n*)"
                    "[BODY] == pat(*\nnode_pocket_id_mail_failures_last_window 0\n*)"
                  ];
                  alerts = discordAlert "Pocket ID could not send mail, or its failure collector stopped writing. Check: journalctl -u pocket-id --grep 'failed to' --no-pager -n 20, journalctl -u pocket-id-mail-failures -n 20, then docs/services/pocket-id.md (the SMTP bullet)";
                })
                (mkHttpCheck {
                  name = "oauth2-proxy";
                  group = "Infrastructure";
                  url = "http://localhost:${toString config.services.oauth2-proxy-config.port}/ping";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 500"
                  ];
                  alerts = discordAlert "oauth2-proxy down — all external service access broken";
                })
                (mkHttpCheck {
                  name = "Caddy Catch-All 404";
                  group = "Infrastructure";
                  url = "https://catchall-probe.home.lan/";
                  conditions = [
                    "[STATUS] == 404"
                    "[RESPONSE_TIME] < 1000"
                    "[CERTIFICATE_EXPIRATION] > 168h"
                  ];
                  alerts = discordAlert "Caddy catch-all regressed: an unknown *.home.lan host no longer answers 404 (301/308 = a redirect was reintroduced; TLS failure = the wildcard cert mint broke). The wildcard DNS record still resolves unknown names, so this must stay a 404 page";
                })
                # The TLS wedge (2026-12-15: 1 h 47 min; docs/services/caddy.md,
                # "The TLS wedge"). One real TLS handshake through the edge
                # every minute under a tight timeout: when it hangs, every
                # HTTPS site is down while port 80 keeps answering, and only a
                # restart of Caddy ends it. A plain certificate or service
                # fault fails fast; a hang is the wedge.
                (mkHttpCheck {
                  name = "Caddy TLS Handshake (the wedge)";
                  group = "Infrastructure";
                  url = "https://tls-wedge-probe.${domain}/";
                  interval = "1m";
                  client.timeout = "10s";
                  conditions = [
                    "[STATUS] == 404"
                    "[RESPONSE_TIME] < 5000"
                    "[CERTIFICATE_EXPIRATION] > 168h"
                  ];
                  alerts = discordAlert "Caddy TLS wedge: a TLS handshake through the edge hangs. Every HTTPS site is down while port 80 still answers (2026-12-15: 1 h 47 min). Read the journal of caddy.service for a panic of tls.cache.maintenance, then: sudo systemctl restart caddy.service. Runbook: docs/services/caddy.md, The TLS wedge";
                })
                (mkHttpCheck {
                  name = "ClickHouse";
                  group = "Infrastructure";
                  url = "http://127.0.0.1:${toString ports.signoz-clickhouse-http}/ping";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 1000"
                  ];
                  alerts = discordAlert "ClickHouse down — SigNoz observability broken (traces, logs, metrics)";
                })
                # Forgejo + Forgejo Mirror Sync checks moved to their owning
                # module (services.integration.forgejo.checks).
                (mkHttpCheck {
                  name = "Stuck D-State Processes";
                  group = "Infrastructure";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*system_stuck_dstate_processes 0*)"
                  ];
                  alerts = discordAlert "Processes stuck in uninterruptible D-state for >1h — unkillable even by SIGKILL (driver/firmware wedge, amdxdna class 2026-09-04). Every restart of the owning unit strands another corpse; REBOOT is the only fix. Find them: ps -eo pid,stat,wchan:30,etime,comm, then filter the STAT column for lines starting with D";
                })
                # Watch-the-watcher (fleet-stabilization F25/F26): the
                # 2026-10-18..25 dup-row regression made every /metrics
                # scrape fail whole (HTTP 500, "was collected before") and
                # host metrics went blind for 7 days while every OTHER
                # :9400-based check silently degraded with it. This check
                # names the exporter itself: 200 + the textfile sentinel at
                # zero. node_textfile_scrape_error flips 1 on ANY textfile
                # parse/dup error, and its absence (collector gone dark)
                # fails the pat() too.
                (mkHttpCheck {
                  name = "Node Exporter Textfile Health";
                  group = "Infrastructure";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*node_textfile_scrape_error 0*)"
                  ];
                  alerts = discordAlert "node_exporter /metrics is failing (scrape 500 or textfile errors) — host metrics are BLIND; every :9400-based check is degraded with it. The 2026-10-18 class: duplicate rows in a textfile .prom (system_health.prom) reject the whole scrape. Check: journalctl -u prometheus-node-exporter --since -30m --grep 'collected metric', then ls -la /var/lib/prometheus-node-exporter/textfile_collectors and validate the newest .prom for duplicate series";
                })
                # Enabled-but-inactive detection net (the 2026-09-14
                # pool-dropout class: an enabled daemon nobody started ran
                # 3 h dark with every event-driven layer green). The
                # system-health sweep (collectEnabledInactive: system +
                # monitored user managers) emits the aggregate below; the
                # per-unit series (system_unit_enabled_inactive{manager,
                # unit}) name the stranded units for triage. Benign
                # permanently-inactive shapes (hardware-absent dbus
                # daemons, event-driven dispatchers, timer-triggered
                # helpers) belong in services.system-health.
                # enabledInactiveAllowlist — anything left over is a REAL
                # stranding and pages. scrape_errors leg keeps the sweep
                # itself honest (fail-closed).
                (mkHttpCheck {
                  name = "Enabled But Inactive Units";
                  group = "Infrastructure";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    # Anchored fail-closed pairs (pat() rules,
                    # docs/agents/monitoring.md): the == arm proves the line
                    # exists (dead sweep fails closed); the != arm is
                    # newline-anchored so the metric's own HELP comment can
                    # never phantom-green it (the unanchored form matched
                    # "…errors 1 if the…" verbatim — §10 lint catch).
                    "[BODY] == pat(*\nsystem_units_enabled_inactive_scrape_errors *)"
                    "[BODY] != pat(*system_units_enabled_inactive_scrape_errors 0\n*)"
                    "[BODY] == pat(*\nsystem_units_enabled_inactive *)"
                    "[BODY] != pat(*system_units_enabled_inactive 0\n*)"
                  ];
                  alerts = discordAlert "Enabled-but-inactive units stranded (the pool-dropout class: an enabled daemon nobody started). Enumerate: grep system_unit_enabled_inactive on localhost:${toString nodePort}/metrics — each series names manager+unit. Usual shapes: a failed dependency left it down (systemctl status <unit>, journalctl -u <unit>), or a stop-path consumed it without restart. First live catch 2026-11-08: llama-embeddings stranded by a failed post-crash-calm-gate dependency";
                })
                # The old "Homepage" check died with homepage-dashboard
                # (2026-09 merge). The dashboard is PapDashboard now; its
                # /api/health check lives in the papdashboard registry entry.
                (mkHttpCheck {
                  name = "Immich";
                  group = "Media";
                  url = "http://localhost:${toString config.services.immich.port}/api/system-config";
                  conditions = [
                    "[STATUS] == 401"
                    "[RESPONSE_TIME] < 1000"
                  ];
                })
                (mkHttpCheck {
                  name = "Paperless";
                  group = "Documents";
                  url = "http://localhost:${toString config.services.paperless.port}/accounts/login/";
                  # SSO-only mode (2026-09-02): the login page must show the
                  # Pocket ID provider form with the JS auto-submit mounted
                  # (PAPERLESS_REDIRECT_LOGIN_TO_SSO is a CLIENT-SIDE
                  # redirect — paperless's template auto-submits the first
                  # provider form; there is no 302) and NO password input
                  # (PAPERLESS_DISABLE_REGULAR_LOGIN — the flags ride in the
                  # paperless-oidc-setup env file, so a 200 with a password
                  # field means the bridge degraded and break-glass is
                  # serving: visible, non-silent).
                  conditions =
                    if config.services.pocket-id-config.enable then
                      [
                        "[STATUS] == 200"
                        "[RESPONSE_TIME] < 1000"
                        "[BODY] == pat(*oidc/pocket-id*)"
                        "[BODY] == pat(*getElementById*)"
                        "[BODY] != pat(*type=\"password\"*)"
                      ]
                    else
                      [
                        "[STATUS] == 200"
                        "[RESPONSE_TIME] < 1000"
                        "[BODY] == pat(*Paperless-ngx sign in*)"
                      ];
                  alerts = discordAlert "Paperless SSO degraded — login page lost the Pocket ID auto-submit flow or the password form is back (bridge problem: journalctl -u paperless-oidc-setup)";
                })
                (mkHttpCheck {
                  name = "Paperless Tika";
                  group = "Documents";
                  url = "http://localhost:${toString ports.tika}/";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 2000"
                  ];
                  alerts = discordAlert "Paperless Tika parser down — Office/e-mail documents will fail to consume until it recovers";
                })
                (mkHttpCheck {
                  name = "Paperless Gotenberg";
                  group = "Documents";
                  url = "http://localhost:${toString ports.gotenberg}/health";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 2000"
                  ];
                  alerts = discordAlert "Paperless Gotenberg down — Office-to-PDF conversions will fail until it recovers";
                })
                {
                  name = "NATS JetStream";
                  group = "Infrastructure";
                  url = "tcp://127.0.0.1:${toString ports.nats}";
                  interval = "60s";
                  conditions = [ "[CONNECTED] == true" ];
                  alerts = discordAlert "NATS broker down — journal mesh real-time ingestion degraded (bank-sync publishes fail after sync cycles; the 15-min file pipeline stays break-glass). Check: journalctl -u nats -n 50";
                }
                (mkHttpCheck {
                  name = "SigNoz";
                  group = "Monitoring";
                  url = "http://localhost:${toString config.services.signoz.settings.queryService.port}/api/v1/health";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 1000"
                  ];
                  alerts = discordAlert "SigNoz observability platform down — no metrics/alerts";
                })
                (mkHttpCheck {
                  name = "SigNoz Web UI";
                  group = "Monitoring";
                  url = "http://localhost:${toString config.services.signoz.settings.queryService.port}/";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    # Liveness + health: the SPA shell is served (the API 404
                    # page is plain text, not HTML). Leading "<" also keeps the
                    # pre-deploy-check pat() metric extractor from treating
                    # this as a Prometheus metric name.
                    "[BODY] == pat(*<title data-react-helmet*)"
                    "[RESPONSE_TIME] < 1000"
                  ];
                  alerts = discordAlert "SigNoz web UI not serving — https://signoz.home.lan returns 404";
                })
                (mkHttpCheck {
                  name = "SigNoz Alert Rules Provisioned";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  # HELP line is "# HELP system_signoz_alert_rules_healthy 1 if ..." — a bare
                  # pat(*metric 1*) would match the comment and stay green when the value is 0.
                  # Assert absence of the 0-value line plus presence of the metric instead.
                  conditions = [
                    "[BODY] != pat(*system_signoz_alert_rules_healthy 0\n*)"
                    "[BODY] == pat(*\nsystem_signoz_alert_rules_healthy *)"
                  ];
                  alerts = discordAlert "SigNoz alert rules not provisioned — observability gap, no alerts will fire";
                })
                (mkHttpCheck {
                  name = "SigNoz OTLP Receiver";
                  group = "Monitoring";
                  url = "http://localhost:${toString ports.signoz-otlp-http}/";
                  interval = "2m";
                  conditions = [
                    "[STATUS] < 500"
                  ];
                  alerts = discordAlert "SigNoz OTLP receiver not responding — distributed tracing will silently fail for all services";
                })
                # Telemetry coverage audit (signoz-coverage.nix): the registry
                # demands spans from every enforced service; missing counts
                # services whose traces went dark. Anchored value-check form
                # (real newline in the nix string — the 2026-08-22 escape
                # trap); [1-9] catches any nonzero value including multi-digit.
                (mkHttpCheck {
                  name = "SigNoz Traces Coverage";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nsignoz_traces_missing *)"
                    "[BODY] != pat(*\nsignoz_traces_missing [1-9]*)"
                    "[BODY] == pat(*\nsignoz_coverage_scrape_errors *)"
                    "[BODY] != pat(*\nsignoz_coverage_scrape_errors [1-9]*)"
                  ];
                  alerts = discordAlert "SigNoz trace coverage gap — a registered service stopped sending spans (or the coverage collector failed): silent observability hole. Check signoz_traces_reporting in :9400/metrics for which service went dark";
                })
                (mkHttpCheck {
                  name = "SigNoz Logs Pipeline Fresh";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nsignoz_logs_pipeline_stale *)"
                    "[BODY] != pat(*\nsignoz_logs_pipeline_stale [1-9]*)"
                  ];
                  alerts = discordAlert "SigNoz journald logs pipeline stale — no log records ingested for >30 min (all service logs dark)";
                })
                # Migrator-gap guard (signoz-migrator-guard.nix): the 1010
                # squash-gap class — a known incremental-sync ClickHouse
                # migration without a finished row (never healed by the
                # high-water-mark migrator), an applied row unknown to the
                # pinned source, or a row stuck in status=failed. All four
                # metrics are anchored two-leg (presence + not-nonzero) so a
                # dead collector fails the presence legs.
                (mkHttpCheck {
                  name = "SigNoz Migrator Guard";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nsignoz_migrator_guard_scrape_errors *)"
                    "[BODY] != pat(*\nsignoz_migrator_guard_scrape_errors [1-9]*)"
                    "[BODY] == pat(*\nsignoz_migrator_missing_applied_total *)"
                    "[BODY] != pat(*\nsignoz_migrator_missing_applied_total [1-9]*)"
                    "[BODY] == pat(*\nsignoz_migrator_unknown_applied_total *)"
                    "[BODY] != pat(*\nsignoz_migrator_unknown_applied_total [1-9]*)"
                    "[BODY] == pat(*\nsignoz_migrator_failed_applied_total *)"
                    "[BODY] != pat(*\nsignoz_migrator_failed_applied_total [1-9]*)"
                  ];
                  alerts = discordAlert "SigNoz migrator gap — a known ClickHouse migration never applied (the 1010 squash-gap class) or migration state drifted from the pinned source. Read signoz_migrator_*_applied{database,migration} rows in :9100/metrics for the offender; runbook docs/services/signoz.md";
                })
                # Gap budget ratchet (signoz-coverage.maxUpstreamGaps): fires
                # when the registry's upstream-gap count GROWS past the budget
                # — new silent noops may not slip in unnoticed. Lower the
                # budget as gaps close; raising it is a conscious commit.
                (mkHttpCheck {
                  name = "SigNoz Trace Gap Budget";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nsignoz_traces_upstream_gaps_over_threshold *)"
                    "[BODY] != pat(*\nsignoz_traces_upstream_gaps_over_threshold [1-9]*)"
                  ];
                  alerts = discordAlert "SigNoz upstream trace-gap budget exceeded — a new silent-noop service entered the registry. Instrument it upstream and flip its wiring, or consciously raise services.signoz-coverage.maxUpstreamGaps (the ratchet goes DOWN as gaps close)";
                })
                # Evaluator deadman (signoz-evaluator-deadman.nix): the only
                # watcher that pages when the SigNoz rule EVALUATOR goes
                # silently dark (2026-10-12: 13.5 min silent, unit still
                # "active", every SigNoz rule blind, no self-watch possible).
                # Lives on gatus deliberately — an independent process with an
                # independent Discord path, so the alert fires exactly when
                # the evaluator cannot. Two-leg anchored pats (presence +
                # not-the-bad-value); absence (file rejected/collector dead)
                # fails the presence legs fail-closed.
                (mkHttpCheck {
                  name = "SigNoz Evaluator Deadman";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "2m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nsystem_signoz_evaluator_alive *)"
                    "[BODY] != pat(*\nsystem_signoz_evaluator_alive 0*)"
                    "[BODY] == pat(*\nsystem_signoz_evaluator_scrape_errors *)"
                    "[BODY] != pat(*\nsystem_signoz_evaluator_scrape_errors [1-9]*)"
                    "[BODY] == pat(*\nsystem_signoz_evaluator_log_age_seconds *)"
                  ];
                  alerts = discordAlert "SigNoz rule evaluator silent for 10+ min (deadman) — EVERY SigNoz rule is blind and none can fire; alerting rides gatus because the dead evaluator cannot page for itself. Check: journalctl -u signoz -n 50 (eval lines), systemctl status signoz-evaluator-deadman, cat /var/lib/prometheus-node-exporter/textfile_collectors/signoz-evaluator-deadman.prom";
                })
                # Twenty CRM check moved to its owning module
                # (services.integration.twenty.checks).
                {
                  name = "TaskChampion";
                  group = "Productivity";
                  url = "tcp://127.0.0.1:${toString config.services.taskchampion-sync-server.port}";
                  interval = "60s";
                  conditions = [ "[CONNECTED] == true" ];
                  alerts = discordAlert "TaskChampion sync server down — task syncing broken";
                }
                (mkHttpCheck {
                  name = "Node Exporter";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  alerts = discordAlert "Node exporter down — system metrics monitoring blind";
                })
                {
                  name = "DNS Resolver";
                  group = "Infrastructure";
                  url = "127.0.0.1";
                  dns = {
                    query-name = "google.com";
                    query-type = "A";
                  };
                  interval = "60s";
                  conditions = [ "[DNS_RCODE] == NOERROR" ];
                  alerts = discordAlert "Local DNS resolver down — name resolution failing";
                }
                {
                  name = "DNS Resolver TCP";
                  group = "Infrastructure";
                  url = "tcp://127.0.0.1:53";
                  interval = "60s";
                  conditions = [ "[CONNECTED] == true" ];
                }
                # "DNS Blocker" (the HTTP /health probe) moved into the
                # service's OWN registry entry (services.integration.dnsblockd
                # .checks, 2026-10-28): the owner of a service declares its
                # endpoint check, so a dnsblockd change cannot leave a stale
                # copy here. The DNS PROTOCOL probes below stay: they assert
                # the :53 contract and have no endpoint shape.
                {
                  name = "Upstream DNS (Quad9)";
                  group = "Infrastructure";
                  url = "9.9.9.9";
                  dns = {
                    query-name = "google.com";
                    query-type = "A";
                  };
                  interval = "5m";
                  conditions = [ "[DNS_RCODE] == NOERROR" ];
                }
                {
                  name = "Upstream DNS DoT (Mullvad)";
                  group = "Infrastructure";
                  url = "tcp://dot.mullvad.net:853";
                  interval = "5m";
                  conditions = [ "[CONNECTED] == true" ];
                  alerts = discordAlert "Mullvad DoT upstream unreachable — DNS-over-TLS path broken";
                }
                # 2026-11-11 forwarder-outage class (4.5h invisible): the
                # google.com probes above pass on CACHED answers while every
                # cold upstream query fails (storm packet loss starving the
                # DoT dials to 1.1.1.1/9.9.9.9:853), and Upstream Quad9
                # carries no alerts. This probe asks a name only an upstream
                # round-trip can answer: a nonexistent subdomain of a real
                # zone, live-verified NOERROR+NODATA via both 127.0.0.1 and
                # 1.1.1.1 (2026-11-11). Never positively cacheable; at worst
                # dnsblockd negative-caches it for one SOA TTL, bounding
                # detection latency instead of leaving the outage invisible.
                {
                  name = "DNS Forwarder Cold";
                  group = "Infrastructure";
                  url = "127.0.0.1";
                  dns = {
                    query-name = "gatus-cold-probe.example.com";
                    query-type = "A";
                  };
                  interval = "60s";
                  conditions = [ "[DNS_RCODE] == NOERROR" ];
                  alerts = discordAlert "dnsblockd forwarder path dead: cold queries fail while cached names still serve (upstream DoT/UDP egress broken or storm-starved, 2026-11-11 class)";
                }
                {
                  name = "DNS Blocking Active";
                  group = "Infrastructure";
                  url = "127.0.0.1";
                  dns = {
                    query-name = "ads.google.com";
                    query-type = "A";
                  };
                  interval = "5m";
                  conditions = [ "[BODY] == ${config.services.dns-blocker.blockIP}" ];
                  alerts = discordAlert "DNS blocking not active — ads.google.com resolved without block";
                }
                # Outbound email channel DNS record set (2026-11-15
                # funnel-reactivation batch; recipe: CV
                # docs/operations/health-alerting.md §"Outbound email
                # channel"). The 11-15 outage class was a VALUE drift:
                # existence stayed true through the outage while a STALE
                # retired-account DKIM key served, so every check here pins
                # the EXPECTED value, not record presence. Value truth is
                # the domains repo (~/projects/domains
                # artmann.tech.tf module "resend_artmann_tech" — the IaC
                # copy of the Resend dashboard's demanded records); if the
                # dashboard's current values ever differ from the repo,
                # THIS check pages exactly that drift. dig-verified green
                # against live DNS at authoring time (2026-11-16).
                {
                  name = "Resend DKIM Record";
                  group = "Infrastructure";
                  url = "127.0.0.1";
                  dns = {
                    query-name = "resend._domainkey.artmann.tech";
                    query-type = "TXT";
                  };
                  interval = "30m";
                  conditions = [
                    "[DNS_RCODE] == NOERROR"
                    # Anchor the key PREFIX and TAIL (both deliberately
                    # slash-free: gatus's pattern.Match strips "/" —
                    # monitoring.md escape-layers trap) so a replaced OR
                    # truncated key fails the value match.
                    "[BODY] == pat(*p=MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQCvR0rYzDbRWi7WthgCLkPTpDsLktzIXbzP3*)"
                    "[BODY] == pat(*y2P6G36moXDvJvHez6JQIDAQAB*)"
                  ];
                  alerts = discordAlert "resend._domainkey.artmann.tech serves the WRONG DKIM key — value drift from the domains repo resend module (the 2026-11-15 stale-retired-key outage class): Resend signatures fail and every relayed send hard-bounces. Fix: update the dkim_value in domains repo artmann.tech.tf from the Resend dashboard, redeploy the DNS records, verify with dig +short TXT resend._domainkey.artmann.tech";
                }
                {
                  name = "Resend send CNAME";
                  group = "Infrastructure";
                  url = "127.0.0.1";
                  dns = {
                    query-name = "send.artmann.tech";
                    query-type = "CNAME";
                  };
                  interval = "30m";
                  conditions = [
                    "[DNS_RCODE] == NOERROR"
                    "[BODY] == pat(*send.forge.rmta.net*)"
                  ];
                  alerts = discordAlert "send.artmann.tech CNAME drift — the Resend return-path/SPF routing record no longer points at send.forge.rmta.net (value truth: domains repo resend_artmann_tech module). MAIL FROM alignment breaks; expect bounces/delivery degradation";
                }
                {
                  name = "Resend rsend CNAME";
                  group = "Infrastructure";
                  url = "127.0.0.1";
                  dns = {
                    query-name = "rsend.artmann.tech";
                    query-type = "CNAME";
                  };
                  interval = "30m";
                  conditions = [
                    "[DNS_RCODE] == NOERROR"
                    "[BODY] == pat(*rsend-euw1.forge.rmta.net*)"
                  ];
                  alerts = discordAlert "rsend.artmann.tech CNAME drift — the Resend SPF-routing record no longer points at rsend-euw1.forge.rmta.net (value truth: domains repo resend_artmann_tech module); Resend domain verification degrades";
                }
                (mkHttpCheck {
                  name = "External HTTPS";
                  group = "Infrastructure";
                  url = "https://api.github.com/zen";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 3000"
                  ];
                  alerts = discordAlert "External HTTPS connectivity lost — server cannot reach the internet";
                })
              ]
              # OpenSEO check moved to its owning module
              # (services.integration.openseo.checks, 2026-10-25 registration).
              ++ [
                (mkHttpCheck {
                  name = "EMEET PIXY";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*system_emeet_pixyd_expected_down 0*)"
                  ];
                  alerts = discordAlert "EMEET PIXY daemon down with graphical session active — webcam auto-management broken. Check: systemctl --user status emeet-pixyd";
                })
                (mkHttpCheck {
                  name = "GPU VRAM Metrics";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*node_amdgpu_mem_info_vram_used_bytes*)"
                    "[BODY] == pat(*node_amdgpu_gpu_busy_percent*)"
                  ];
                })
                (mkHttpCheck {
                  name = "ZRAM Fill";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "2m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*system_zram_swap_fill_percent*)"
                    "[BODY] == pat(*system_zram_fill_over_threshold 0*)"
                  ];
                  alerts = discordAlert "zram swap over 90% full — with zram as the ONLY swap the kernel falls back to page-cache reclaim once full, the BTRFS I/O storm precursor. Free memory NOW (systemd-cgtop, smem) before the device hits 100%. Metric: system_zram_swap_fill_percent (node_exporter textfile collector, updated every 2min)";
                })
                (mkHttpCheck {
                  name = "USB Flap Rate";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*usb_flap_disconnects_total*)"
                    "[BODY] == pat(*usb_flap_rate_over_threshold 0*)"
                    "[BODY] == pat(*usb_flap_scrape_errors 0*)"
                  ];
                  alerts = discordAlert "USB disconnect storm — the rolling-hour flap rate crossed the threshold (2026-08-16 enclosure-storm / 2026-08-22 JMS567-wedge class). Inspect before it wedges: journalctl -g 'USB disconnect' (NO -k — cross-boot), bash scripts/das-link-recovery-check.sh, cat /var/lib/prometheus-node-exporter/textfile_collectors/usb-flap.prom. Physical fix is cable/power reseat (VBUS!), never automatable";
                })
                (mkHttpCheck {
                  name = "Root Disk Space";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*node_filesystem_avail_bytes*)"
                  ];
                })
                (mkHttpCheck {
                  name = "Root FS Early Warning (93%)";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  # 2026-09-28: the "Root Disk Space" check above is
                  # presence-only — it can NEVER go red however full / gets.
                  # This is the missing threshold (SUPERB host-health M10):
                  # fire at 93% collector-scale (statvfs — reads ~3pp below
                  # df's reserve-inflated Use%; df said 90% while this metric
                  # read 86), well before CV's own 97.3% health-fail cliff.
                  # POLARITY (caught in 22:49 self-review, pre-deploy): gatus
                  # conditions must hold in the HEALTHY state — the first
                  # cut matched the alert band (93-99) with == and would have
                  # been permanently RED at the live 86%. Negative patterns
                  # (repo precedent: line 343) flip it: green unless the root
                  # line reads 93-99 or 100. If the metric LINE VANISHES the
                  # negatives pass vacuously — the Storage Collector Health
                  # check owns collector death, this one owns the threshold.
                  # 2026-10-27 S7 (storage-crisis plan): this check was a
                  # PHANTOM-GREEN from birth — the pattern hardcoded label
                  # order device,mount_point,fstype, but node_exporter exposes
                  # textfile series with ALPHABETICAL labels (device,fstype,
                  # mount_point), so the literal label segment never matched
                  # and both negative conditions passed vacuously at a live 94%
                  # (gatus sqlite: zero UNHEALTHY events ever). The [3-9] class
                  # itself is fine — gatus pat() is Go filepath.Match, where
                  # character classes ARE supported ({a,b} alternation is NOT).
                  # The fixed pattern pins device + mount_point and wildcards
                  # the label span between them, immune to label reordering.
                  # A/B-verified against the live /metrics body before deploy.
                  # 2026-12-31: the THIRD phantom green, the device name.
                  # The kernel numbers the two NVMe devices per boot, and
                  # since the boot of 2026-12-21 the root is /dev/nvme0n1p6,
                  # so the label pinned to nvme1n1p6 matched nothing and the
                  # check stayed green from 89 to 98 percent used. The
                  # pattern now names no device: the mount_point alone
                  # selects the line (the shape the /nix check below has
                  # used since 2026-11), and the positive presence leg turns
                  # a vanished line red instead of vacuously green. Proven
                  # on the pinned binary with a scratch instance and three
                  # canned bodies (92, 94, 100): the old pattern was green
                  # on all three, this one red on the last two. Gatus's own
                  # [USED] disk condition read 0 in the same proof and is
                  # no substitute.
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*storage_collector_fs_used_percent{*,mount_point=\"/\"} *)"
                    "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/\"} 9[3-9]*)"
                    "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/\"} 100*)"
                  ];
                  # ALERT DESCRIPTIONS must not contain " or \ — gatus
                  # hard-fails the WHOLE config at startup (v5.36.0: "alert
                  # description must not have \" or \\") and crash-loops the
                  # service (live 2026-09-29: the quoted metric label here
                  # killed gatus for ~16h, popup storm every 5s). Keep alert
                  # descriptions quote-free; conditions/patterns are exempt.
                  alerts = discordAlert "Root filesystem >=93% used (collector scale, statvfs) — approaching the 97.3% health-fail cliff. Follow docs/operations/disk-cleanup-proposal-2026-09-28.md (btrfs snapshot/retention audit is the biggest lever), the coredump vacuum (~958MB), nix-gc (auto-blocked below 5GiB btrfs unalloc), and btrbk snapshot retention. Live value: storage_collector_fs_used_percent mount_point=/.";
                })
                (mkHttpCheck {
                  name = "Nix Store Usage";
                  group = "Filesystem";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  # /nix (Samsung tlc subvol) previously had NO threshold check:
                  # the 7d GC retention change (2026-09-29, de0feb7e) makes store
                  # growth the cost side of the rollback-depth tradeoff, and the
                  # only backstop was nix min-free = 5GB (a cliff, not a warning).
                  # Threshold 90 leaves headroom above the live ~83% (2026-11-09)
                  # for GC-retention growth while firing well before min-free
                  # blocks a full store. Order-immune anchored form (2026-10-27
                  # S7 phantom-green lesson): node_exporter sorts textfile labels
                  # alphabetically (device,fstype,mount_point), so mount_point is
                  # pinned LAST after a wildcard — immune to label reordering —
                  # and the presence leg fails closed if the metric line vanishes.
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*storage_collector_fs_used_percent{*,mount_point=\"/nix\"} *)"
                    "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/nix\"} 9[0-9]*)"
                    "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/nix\"} 100*)"
                  ];
                  alerts = discordAlert "/nix (Samsung) crossed 90% used — store growth is now the cost side of the 7d GC-retention tradeoff and min-free 5GB is the next backstop (a cliff, not a warning). Levers: nix-collect-garbage --delete-older-than 3d (owner decision on retention), flake input sweeps, check what grew: du -xsh /nix/store 2>/dev/null | head, btrfs filesystem usage /nix. Live value: storage_collector_fs_used_percent mount_point=/nix.";
                })
                (mkHttpCheck {
                  name = "Root Auto-Prune Floor (90%)";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  # The 10-02 outage ladder had an empty rung between this
                  # check and the 100% outage: root-prune-guard (5-min
                  # timer, snapshots.nix) fills it — above 90% df scale it
                  # runs the fail-safe btrbk root retention prune
                  # IMMEDIATELY, and this check is red for the WHOLE
                  # excursion (auto-remediation already applied), resolving
                  # when usage drops below 90. Polarity per the house rule:
                  # anchored presence leg + negative on the alert value.
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nroot_prune_guard_fired *)"
                    "[BODY] != pat(*\nroot_prune_guard_fired 1\n*)"
                  ];
                  alerts = discordAlert "Root filesystem crossed 90 percent (df scale) and the auto-prune floor FIRED: btrbk root retention prune ran immediately (latest-common send parents are force-preserved, so the incremental chain cannot break). This is auto-remediation engaged, not an outage, but the root is in the band where the 10-02 100 percent ENOSPC outages started. Check what is filling /, whether usage is falling across cycles, and journalctl -u root-prune-guard (prune_exit nonzero: a live nightly btrbk run or a detached /mnt/pool makes prune skip; the next 5-min cycle retries). Resolves below 90.";
                })
                (mkHttpCheck {
                  name = "BTRFS Chunk Health";
                  group = "Filesystem";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*btrfs_device_unallocated_pct*)"
                    "[BODY] == pat(*btrfs_metadata_utilization_pct*)"
                    "[BODY] == pat(*btrfs_health_critical 0*)"
                  ];
                  alerts = discordAlert "BTRFS space health CRITICAL — device-unallocated <5% or metadata pool >90% (metadata-ENOSPC precursor, the 2026-06-26 crash class). nix-gc is auto-blocked below a 5GiB unalloc floor or metadata >90%. Recover: 'sudo systemctl start btrfs-balance-metadata.service' (needs >=5GiB unalloc), expire old btrbk snapshots, or use the 10GiB emergency reserve at /btrfs-emergency-reserve. Live values: btrfs_device_unallocated_pct / btrfs_metadata_utilization_pct.";
                })
                (mkHttpCheck {
                  name = "BTRFS Pool Metadata Fill";
                  group = "Filesystem";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  # The pool (fsid f981fc51, label pool) sat at 98% metadata
                  # while the system btrfs.prom reported 58% (a different
                  # filesystem): the metadata-ENOSPC precursor had no alert
                  # on the pool at all. The crate's per-fsid gauge is
                  # order-immune via the wildcard label span;
                  # metadata_used_warn is 1 when fill is at/above 90%.
                  # Pinned by fsid + label. A bare wildcard is unusable here:
                  # gatus pattern.Match strips / and calls filepath.Match,
                  # whose * spans newlines, so it matched the armed text in
                  # this metric's HELP comment (caught by the 2026-12-13 VM
                  # leg); a hex character class with a dash is a Go pattern
                  # SYNTAX ERROR ([0-9a-f-]), which Match reports as no
                  # match. The pool is the only filesystem near the metadata
                  # danger line; the system btrfs_metadata_utilization_pct
                  # check covers the rest.
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nstorage_collector_btrfs_metadata_used_warn{fsid=\"f981fc51-e1c2-419d-8c5f-e7b2a6f6c00f\",label=\"pool\"} *)"
                    "[BODY] != pat(*\nstorage_collector_btrfs_metadata_used_warn{fsid=\"f981fc51-e1c2-419d-8c5f-e7b2a6f6c00f\",label=\"pool\"} 1\n*)"
                  ];
                  alerts = discordAlert "BTRFS metadata is at/above 90 percent on at least one filesystem (per-fsid storage-collector gauge; the pool hit 98 percent in Dec 2026 while the system btrfs collector reported a different filesystem). This is the metadata-ENOSPC precursor: balance metadata, expire snapshots, or use the emergency reserve. Recover: sudo systemctl start btrfs-balance-metadata.service (needs >=5GiB unalloc). Live series: storage_collector_btrfs_metadata_used_percent and storage_collector_btrfs_metadata_used_warn.";
                })
                (mkHttpCheck {
                  name = "BTRFS Pool Headroom";
                  group = "Filesystem";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  # Pool-only, pinned by fsid: the crate also arms
                  # headroom_low for a 1 MiB unlabeled btrfs, so an any-fsid
                  # check would stay permanently red and desensitize the
                  # alert. Pinning the label alone is not enough: gatus pat()
                  # is filepath.Match, whose * spans newlines, so a wildcard
                  # before label could match a pool label from ANOTHER metric
                  # family (the S7 phantom-green lesson, inverted). The gauge
                  # is emitted ONLY while armed, so there is deliberately no
                  # presence leg: absent means healthy (collector death is the
                  # Storage Collector Health check's job).
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] != pat(*\nstorage_collector_btrfs_headroom_low{fsid=\"f981fc51-e1c2-419d-8c5f-e7b2a6f6c00f\",label=\"pool\"} 1\n*)"
                  ];
                  alerts = discordAlert "Pool (label pool) device-unallocated headroom is below 5 GiB: balance and metadata operations can ENOSPC or freeze (the 2026-08-24 signature). Run btrfs filesystem usage /mnt/pool, expire snapshots, and do not start a balance below the 5GiB unalloc floor. Live series: storage_collector_btrfs_unallocated_bytes label pool.";
                })
                (mkHttpCheck {
                  name = "BTRFS Scrub Errors";
                  group = "Filesystem";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "10m";
                  # Split from the old "BTRFS Scrub Health" (2026-09-15): the
                  # single error_free composite conflated ERRORS with an
                  # incomplete last scrub — a guard-deferred or RUNNING scrub
                  # red the check with zero errors. Errors now have their own
                  # composite; incompleteness moved to "BTRFS Scrub
                  # Incomplete".
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] != pat(*btrfs_scrub_errors_present 1\n*)"
                    "[BODY] == pat(*\nbtrfs_scrub_errors_present *)"
                  ];
                  alerts = discordAlert "BTRFS scrub found errors — potential data corruption. Run 'btrfs scrub status /' and 'btrfs scrub status /data' to investigate. Check Prometheus btrfs_scrub_errors_total for details.";
                })
                (mkHttpCheck {
                  name = "BTRFS Scrub Incomplete";
                  group = "Filesystem";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "10m";
                  # The never-finished/interrupted leg, EXCLUDING every
                  # state the system has on record: an incomplete scrub is
                  # EXPECTED while the memory-emergency-guard churn window
                  # is open (btrfs_scrub_deferred_by_guard 1), or while a
                  # boot after the scrub began (a crash or shutdown cut it)
                  # or a scrub-guard deferral of that mount (the next weekly
                  # window answered by policy) is younger than 10 days —
                  # freeze #67's crash-cut scrubs paged as wedged for a week
                  # before 2026-11-30. A RUNNING scrub is also not
                  # incomplete (the old check red during every run). Dark
                  # coverage is the Staleness check's job, not this one.
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] != pat(*btrfs_scrub_incomplete_unexplained 1\n*)"
                    "[BODY] == pat(*\nbtrfs_scrub_incomplete_unexplained *)"
                  ];
                  alerts = discordAlert "BTRFS scrub is incomplete (never started or interrupted) with NO record of what ended or deferred it: no open memory-guard churn window, no boot since the scrub began, and no scrub-guard deferral of that mount in the last 10 days — a silently wedged scrub. (A crash-cut or policy-deferred scrub stays green here; an interrupted or long-unscrubbed mount pages as 'BTRFS Scrub Staleness'.) Check 'btrfs scrub status /' and '/data', the btrfs-scrub@ timers, and the memory-emergency-guard journal for recent trips.";
                })
                (mkHttpCheck {
                  name = "BTRFS Scrub Staleness";
                  group = "Filesystem";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "10m";
                  # Completion-age coverage (2026-10-01, plan P2 #5): a scrub
                  # that FINISHED weeks ago stays green on every other check
                  # while later windows are guard-deferred — and since the
                  # scrub timers dropped Persistent=false, a missed window no
                  # longer catch-ups at boot. 10-day budget = weekly cadence
                  # + storm-era grace; a RUNNING scrub counts as fresh.
                  # Labels are slash-sanitized (root/data/mnt_hot) because
                  # gatus pat() globs cannot match a literal slash. mnt_hot
                  # joined 2026-11-30: from then on the Incomplete check
                  # stays green on an explained interruption of that mount
                  # and no other check watched the tier (its stale gauge had
                  # been emitted and inert). A detached Samsung removes the
                  # line and fails this check, same as root and data.
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] != pat(*\nbtrfs_scrub_stale{mount=\"root\"} 1\n*)"
                    "[BODY] == pat(*\nbtrfs_scrub_stale{mount=\"root\"} *)"
                    "[BODY] != pat(*\nbtrfs_scrub_stale{mount=\"data\"} 1\n*)"
                    "[BODY] == pat(*\nbtrfs_scrub_stale{mount=\"data\"} *)"
                    "[BODY] != pat(*\nbtrfs_scrub_stale{mount=\"mnt_hot\"} 1\n*)"
                    "[BODY] == pat(*\nbtrfs_scrub_stale{mount=\"mnt_hot\"} *)"
                    "[BODY] != pat(*\nbtrfs_scrub_staleness_parse_errors 1\n*)"
                    "[BODY] == pat(*\nbtrfs_scrub_staleness_parse_errors *)"
                  ];
                  alerts = discordAlert "BTRFS scrub coverage is dark: no scrub has FINISHED on /, /data or /mnt/hot within the 10-day budget (weekly cadence + storm grace), or the last scrub on one of them was interrupted (the collector counts an interrupted or never-started scrub as stale at once). Guard-deferred windows no longer catch up at boot (Persistent=false since 2026-10-01) — check 'btrfs scrub status /' and '/data' and '/mnt/hot', the btrfs-scrub@ timers ('systemctl list-timers btrfs-scrub@*'), and the memory-emergency-guard journal for sustained IO storms. If the storm has drained, 'sudo systemctl start btrfs-scrub@-.service btrfs-scrub@data.service btrfs-scrub@mnt-hot.service' re-arms coverage (one scrub runs at a time and the scrub guard re-checks pressure at each start).";
                })
                (mkHttpCheck {
                  name = "BTRFS Emergency Reserve";
                  group = "Filesystem";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "10m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] != pat(*btrfs_emergency_reserve_present 0\n*)"
                    "[BODY] == pat(*\nbtrfs_emergency_reserve_present *)"
                  ];
                  alerts = discordAlert "BTRFS emergency reserve missing — the 10 GiB safety net at /var/tmp/btrfs-emergency-reserve was removed or could not be created (it needs 15 GiB free: 10 for the file, 5 of headroom). Re-provision: 'sudo systemctl start btrfs-emergency-reserve'.";
                })
                (mkHttpCheck {
                  name = "BTRFS Snapshot Canary";
                  group = "Filesystem";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "10m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] != pat(*\nbtrfs_root_snapshots 0\n*)"
                    "[BODY] == pat(*\nbtrfs_root_snapshots *)"
                  ];
                  alerts = discordAlert "ZERO local btrbk snapshots in /mnt/btrfs-root/.snapshots — the incremental-send chain has no local anchor and the rollback window is GONE (2026-09-12 glob-delete incident class: 'sudo btrfs subvolume delete .snapshots/@.20260*' meant as 'du'). If you just deleted them manually: tonight's 23:00 btrbk-root run re-seeds with a full send (~1h QLC read). The rescue tier (.rescue) keeps a separate survivor. Check: ls /mnt/btrfs-root/.snapshots, journalctl -u btrbk-root.";
                })
                (mkHttpCheck {
                  name = "BTRFS Rescue Snapshots";
                  group = "Filesystem";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "10m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] != pat(*\nbtrfs_rescue_snapshots 0\n*)"
                    "[BODY] == pat(*\nbtrfs_rescue_snapshots *)"
                    "[BODY] != pat(*\nbtrfs_rescue_append_only 0\n*)"
                    "[BODY] == pat(*\nbtrfs_rescue_append_only *)"
                  ];
                  alerts = discordAlert "Rescue snapshot tier broken — either no snapshots in /mnt/btrfs-root/.rescue or the chattr +a self-test FAILED (append-only no longer blocks subvolume delete; protection is location-only). This is the glob-delete survivor tier for .snapshots (2026-09-12 incident). Check: systemctl status btrfs-rescue-snapshot, ls -la /mnt/btrfs-root/.rescue, lsattr -d /mnt/btrfs-root/.rescue.";
                })
                (mkHttpCheck {
                  name = "NVMe SMART Metrics";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*node_nvme_temperature_celsius*)"
                    "[BODY] == pat(*node_nvme_percentage_used*)"
                    "[BODY] == pat(*node_nvme_available_spare_percent*)"
                    "[BODY] == pat(*node_nvme_media_errors_total*)"
                  ];
                  alerts = discordAlert "NVMe SMART metrics not being collected — disk health unmonitored";
                })
                (mkHttpCheck {
                  name = "NVMe Collector Key Integrity";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*node_nvme_collector_keys_missing{device=\"nvme-Lexar_SSD_NQ790_2TB_QBC838R010854P220C\"} 0*)"
                  ];
                  alerts = discordAlert "nvme-metrics collector is missing smart-log JSON keys (nvme-cli key rename?). Affected metrics are omitted, not zeroed — but every alert depending on them has gone blind. The 2026-08 phantom-zero bug hid exactly this way for weeks. Check: journalctl -u nvme-metrics -n 20 (logs the available keys)";
                })
                (mkHttpCheck {
                  name = "NVMe Endurance Warning";
                  group = "Filesystem";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "1h";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*node_nvme_endurance_warning{device=\"nvme-Lexar_SSD_NQ790_2TB_QBC838R010854P220C\"} 0*)"
                  ];
                  alerts = discordAlert "NVMe SSD endurance exceeds 50% — plan for drive replacement. Check: nvme smart-log /dev/disk/by-id/nvme-Lexar_SSD_NQ790_2TB_QBC838R010854P220C";
                })
                (mkHttpCheck {
                  name = "Niri Compositor";
                  group = "Monitoring";
                  # 2026-08-24 SDDM hard-down false-negative fix: this check
                  # was a bare presence pat (pat(*niri_running*)) and stayed
                  # GREEN through the whole incident — a presence pat cannot
                  # fail while the textfile exists, whatever the compositor
                  # does. Fail-closed on two layers now: (1) the metric must
                  # appear in VALUE form (line-anchored — also rejects the
                  # value-less-line class that gets whole textfiles dropped),
                  # (2) the collector must be FRESH (system_niri_metrics_fresh,
                  # system-health's mtime composite) — node_exporter serves a
                  # frozen textfile forever, so without (2) a dead collector
                  # leaves every niri check green (memory-guard 2026-09-15
                  # phantom-green class).
                  # Compositor DOWNTIME alerts via "Niri Desktop Died"
                  # (session-aware): niri_running 0 is legitimate when
                  # headless — do NOT assert niri_running 1 here.
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nniri_running *)"
                  ]
                  ++ lib.optionals (config.services.system-health.enable or false) [
                    "[BODY] != pat(*system_niri_metrics_fresh 0\n*)"
                    "[BODY] == pat(*\nsystem_niri_metrics_fresh *)"
                  ];
                  alerts = discordAlert "niri-health-metrics is FROZEN or its textfile broke — compositor observability is DOWN and every other Niri check is blind (node_exporter serves the last content forever). Check: systemctl status niri-health-metrics.timer niri-health-metrics; journalctl -u niri-health-metrics -n 30; ls -la /var/lib/prometheus-node-exporter/textfile_collectors/niri.prom";
                })
                (mkHttpCheck {
                  name = "Niri Graphical Session";
                  group = "Monitoring";
                  # Debug visibility for the loginctl session detector. Was a
                  # bare presence pat — value-blind through the 2026-08-24
                  # SDDM hard-down. Line-anchored VALUE form now: fails when
                  # the line degrades to a comment or a value-less emission.
                  # No alert by design — 0 is legitimate when headless; the
                  # desktop-died check owns the session-without-compositor
                  # condition.
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nniri_graphical_session *)"
                  ];
                })
                (mkHttpCheck {
                  name = "Niri Desktop Died";
                  group = "Monitoring";
                  # VALUE-0 checks are LINE-ANCHORED like the asserted-1 pair
                  # above: pat(*\nniri_desktop_died 0\n*) matches only a real
                  # value line. A future HELP/TYPE comment in niri.prom would
                  # contain "niri_desktop_died 0 if ..." — the bare form
                  # pat(*niri_desktop_died 0*) phantom-greens on it and stays
                  # green even when the real value flips to 1 (2026-08-22
                  # class; niri.prom is one collector rewrite away from HELP
                  # comments).
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nniri_desktop_died 0\n*)"
                  ];
                  alerts = discordAlert "Niri compositor crashed while a graphical session is active — desktop is unresponsive. Check: systemctl --user status niri.service";
                })
                (mkHttpCheck {
                  name = "Helium Duplicate Instance";
                  group = "Monitoring";
                  # 2026-11-08: four concurrent main-profile instances on ONE
                  # profile ran 25h unnoticed — LevelDB LOCK contention broke
                  # extension storage (DeepL) and split history. Verdict is
                  # pre-computed in system-health (pat() can't numeric-compare);
                  # both legs line-anchored per the phantom-green doctrine.
                  # Freshness rides the system-health collector's existing
                  # staleness alerting — no own freshness condition.
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nsystem_helium_duplicate_instance 0\n*)"
                    "[BODY] == pat(*\nsystem_helium_instance_count *)"
                  ];
                  alerts = discordAlert "More than ONE main-profile Helium instance is running — LevelDB contention + split history (2026-11-08 class). Recovery: pgrep -f 'helium --ozone-platform-hint', kill strays by EXPLICIT PID (keep the SingletonLock owner: readlink ~/.config/net.imput.helium/SingletonLock), then journalctl --user -u helium.service -n 30";
                })
                (mkHttpCheck {
                  name = "Helium Passkey Policy";
                  group = "Monitoring";
                  # 2026-12-07: the KeePassXC-Browser passkey policy in
                  # /etc/chromium/policies/managed/extra.json was inert for two
                  # months (a "policy" wrapper that Chromium's config-directory
                  # loader drops). The verdict is pre-computed in system-health
                  # (pat() can't numeric-compare); only the policy line is
                  # alerted on. The vault lines (system_keepassxc_running,
                  # system_keepassxc_proxy_alive) carry no condition here:
                  # the metric knows no session state, and KeePassXC runs only
                  # while a graphical session is up (the keepassxc user unit
                  # starts it at login, in tree since 2026-12-10).
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nsystem_helium_passkey_policy_ok 1\n*)"
                  ];
                  alerts = discordAlert "Helium's KeePassXC passkey policy is inert: /etc/chromium/policies/managed/extra.json no longer hands KeePassXC-Browser its settings (a policy wrapper came back or the policy was dropped). Check the file and the browser-policy-shape assertion; until it is fixed, passkeys fall back to Helium's native flow.";
                })
                (mkHttpCheck {
                  name = "Niri Crash Loop";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nniri_crash_loop 0\n*)"
                  ];
                  alerts = discordAlert "Niri compositor is crash-looping (3+ restarts in 10 min). Check niri journal: journalctl --user -u niri.service -n 50";
                })
                (mkHttpCheck {
                  name = "Niri Zombie Session";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nniri_zombie 0\n*)"
                  ];
                  alerts = discordAlert "Niri is running with NO graphical session (headless zombie) — it will block the next SDDM login with 'A niri session is already running' (2026-08-18 black-screen class). Recover: reboot, or as the user: systemctl --user stop niri.service niri-session-manager.service. Root cause: something pulled graphical-session.target into the user-manager boot transaction — the session-boot-audit eval guard should have caught it at eval time.";
                })
                (mkHttpCheck {
                  name = "Polkit Agent Slot";
                  group = "Monitoring";
                  # Polkit agent registration (2026-10-04 polkit report §f.11;
                  # probe corrected 2026-12-17): a graphical session with no
                  # agent leaves GUI auth silently dead while every
                  # render-sanity signal stays green. The polkit-agent-metrics
                  # collector owns the verdict (the declared agent unit is
                  # active, scripts/lib/polkit-agent.sh; the report's §f.11
                  # bus-name probe was wrong: libpolkit-agent takes no
                  # session-bus name, and that check never passed). This check
                  # asserts (line-anchored, phantom-green doctrine): the
                  # agent IS registered, the probe itself did not die, and
                  # the session line is present (a degraded textfile fails
                  # the presence leg). owned=1 also covers the legitimate
                  # no-graphical-session case, so SSH-only periods stay green.
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\npolkit_agent_session_active *)"
                    "[BODY] == pat(*\npolkit_agent_slot_owned 1\n*)"
                    "[BODY] == pat(*\npolkit_agent_probe_errors 0\n*)"
                  ];
                  alerts = discordAlert "Polkit agent slot UNOWNED while a graphical session is active — GUI auth (sudo/polkit prompts) silently goes nowhere. The DMS agent registers once at startup and never retries. Recover: as the user: systemctl --user restart dms, or log out and back in. Probe broken instead? journalctl --user -u polkit-agent-metrics -n 30";
                })
                (mkHttpCheck {
                  name = "Memory Guard Backup Starved";
                  group = "Monitoring";
                  # Line-anchored VALUE-0 form (niri pattern): the guard always
                  # emits the gauge, so a 1 here means backup-class churn units
                  # have been guard-stopped > backupStarvationSeconds (6h) —
                  # the 2026-09-26..28 class where three nightly pool receives
                  # starved silently behind a multi-day Zone-6 storm. The
                  # guard's catch-up slot should flip this back to 0 within one
                  # starvation window; a persistent 1 means even the slot could
                  # not run (io PSI never under the resume bar) and the pool
                  # receive chain is bleeding toward the 3-day freshness cliff.
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nmemory_emergency_guard_backup_starved 0\n*)"
                  ];
                  alerts = discordAlert "Nightly btrbk pool receives have been guard-stopped for >6h — backups are starving behind a sustained IO storm (2026-09-26..28: three missed nights). Check: journalctl -u memory-emergency-guard --since -1h | grep -E 'catch-up|re-arm'; ls /mnt/pool/backups/root/. If no catch-up slot is granting, io PSI never drained under the resume bar — a manual quiet-window 'sudo systemctl start btrbk-root.service' closes the gap.";
                })
                (mkHttpCheck {
                  name = "Smartd Disk Monitoring";
                  group = "Monitoring";
                  # Unit-state liveness (postfix/borgbackup shape): smartd has
                  # no HTTP surface, and its failure mode is a SILENT
                  # monitoring hole — the 2026-08-18 exit-16 incident (DAS
                  # re-enumerated with the removable flag, smartd died for
                  # the whole boot, every pool-disk SMART alert vanished
                  # without a page). state_failed covers a dead daemon;
                  # start_limit_hit covers the retry-based DAS-enumeration
                  # tolerance exhausting its 10 restarts in 600s and giving
                  # up (the configuration.nix resilience ladder).
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "2m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*system_service_state_failed{service=\"smartd\"} 0*)"
                    "[BODY] == pat(*system_service_start_limit_hit{service=\"smartd\"} 0*)"
                  ];
                  alerts = discordAlert "smartd is dead or start-limit-crash-looping — NO disk SMART monitoring is running (the 2026-08-18 silent-death class: a vanished DAS member killed smartd and every health alert with it). Check: journalctl -u smartd -n 50 (exit 16 = device missing '-d removable' tolerance), systemctl status smartd, ls -l /dev/disk/by-id/ (device identity, never nvmeN enumeration).";
                })
                (mkHttpCheck {
                  name = "Memory Guard PSI Episodes";
                  group = "Monitoring";
                  # Zone-5 storm-forming early warning (line-anchored VALUE-0
                  # form, backup-starved sibling): the guard's leaky-bucket
                  # episode count is a gauge, so the derived
                  # _psi_episodes_warn flag (>= half the trip bucket — the
                  # same half-band the guard's own self-heal uses) is the
                  # Gatus-comparable form. A sustained 1 pages BEFORE the
                  # Zone-5 trip at psiEpisodeTripCount: the calibrated
                  # 2026-08-31 pre-freeze signature was recurring avg10
                  # episodes for ~2 h while avg60 stayed low — the averages
                  # alone never carried the signal.
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nmemory_emergency_guard_psi_episodes_warn 0\n*)"
                  ];
                  alerts = discordAlert "Memory guard PSI episode bucket is at/above HALF its Zone-5 trip count — episodic avg10 stall episodes are accumulating toward an emergency trip (the 2026-08-31 pre-freeze signature: recurring spikes while avg60 stayed low). Identify the driver BEFORE the trip: journalctl -u memory-emergency-guard --since -2h | grep -iE 'episode|psi', then scripts/io-attribution.sh for the top cgroups; trip fires at 8 episodes.";
                })
                (mkHttpCheck {
                  name = "AW Watcher Attached";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nniri_aw_watcher_late 0\n*)"
                  ];
                  alerts = discordAlert "aw-watcher-window-wayland has NOT attached 10+ min into an active graphical session — window activity tracking is silently dead (2026-09-02 live case: panicked exit 101 ×3 into start-limit-hit with zero alerting). Check: journalctl --user -u activitywatch-watcher-aw-watcher-window-wayland -n 30; recover: systemctl --user reset-failed activitywatch-watcher-aw-watcher-window-wayland && systemctl --user start activitywatch-watcher-aw-watcher-window-wayland";
                })
                (mkHttpCheck {
                  name = "TLS Certificate Expiry";
                  group = "Infrastructure";
                  url = "https://auth.home.lan";
                  interval = "1h";
                  conditions = [
                    "[STATUS] == 200"
                    "[CERTIFICATE_EXPIRATION] > 168h"
                  ];
                  alerts = discordAlert "TLS certificate for *.home.lan expires within 7 days — renew via dnsblockd";
                })
                (mkHttpCheck {
                  name = "Memory Metrics";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  client.timeout = "15s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*node_memory_MemAvailable_bytes*)"
                    "[BODY] == pat(*node_memory_MemTotal_bytes*)"
                  ];
                  alerts = discordAlert "Memory metrics not being collected — memory alerting disabled";
                })
                (mkHttpCheck {
                  name = "Swap Metrics";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*node_memory_SwapFree_bytes*)"
                    "[BODY] == pat(*node_memory_SwapTotal_bytes*)"
                  ];
                  alerts = discordAlert "Swap metrics not being collected — swap alerting disabled";
                })
                (mkHttpCheck {
                  name = "Memory Pressure";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "30s";
                  # 2026-10-21: the 2026-10-08 "fired at memory PSI 0.06%" false
                  # CRITICAL was NOT a wrong-PSI-file read (the metric is
                  # memory-derived, verified at _signoz-metrics.nix) — the
                  # unset gatus HTTP timeout (5s default) let the big
                  # node_exporter /metrics scrape time out under the io-PSI
                  # storm, failing the check. Pin 15s so storm-slowed scrapes
                  # still complete and only a genuine alert=1 fails.
                  client.timeout = "15s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*node_psi_memory_alert 0*)"
                    "[BODY] == pat(*node_psi_scrape_errors 0*)"
                    "[BODY] != pat(*system_psi_metrics_fresh 0\n*)"
                    "[BODY] == pat(*\nsystem_psi_metrics_fresh *)"
                  ];
                  alerts = discordAlert "Memory pressure CRITICAL — node_psi_memory_alert is 1 (some avg10 >50 or full avg10 >10, kernel PERCENT values — NOT 0-1 fractions) OR the metric/scrape is unreachable even with a 15s budget (storm-timeout class: verify psi.prom freshness before diagnosing memory). Risk of OOM cascade. Check Helium/Electron processes. node_psi_scrape_errors 1 = a /proc/pressure file went MISSING (fail-visible leg, 2026-11-13); system_psi_metrics_fresh 0 = psi.prom frozen >300s (collector dead — the derived gauges read phantom-calm).";
                })
                (mkHttpCheck {
                  name = "I/O Stall Rate";
                  group = "Filesystem";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "1m";
                  client.timeout = "15s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*node_psi_io_alert 0*)"
                  ];
                  alerts = discordAlert "I/O pressure STORM — some avg300 >40% with disk corroboration (the 2026-11-08 two-tier bar: the old >10% page tier sat permanently red on this box's chronic 10-50% band; 40% matches the calm-gate's storm refusal and the measured deploy-block storms, calm runs <20%). Raw trend + the storm-forming tier: node_psi_io_some_avg300 / node_psi_io_warning in SigNoz. Idle-disk stalls are phantom (node_psi_io_phantom) and belong to the Stuck D-State check. Check: nvme smart-log, fstrim status, btrfs filesystem usage, scripts/io-attrib.sh for the per-unit driver. REVIEWED 2026-09-19 + 2026-11-08 (permanently-red TODO): the signal is CORRECT by design — a red check means the box is genuinely IO-starved at storm level, do not mute it — fix the readers";
                })
                (mkHttpCheck {
                  name = "System-Health Metrics";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*system_cgroup_mem_anon_bytes*)"
                    "[BODY] == pat(*system_oomd_kills_total*)"
                  ];
                  alerts = discordAlert "system_health.prom is being REJECTED by node_exporter (whole-file textfile parse failure) or the collector died — EVERY system_* metric is blind: crash-loop, zram, oomd, census, thermal, user-unit monitoring all dark. THREE incidents of this class already (2026-09-20 nrestarts value, 2026-10-03 backslash-x2d label, 2026-10-12 census newline glue). Check: journalctl -u prometheus-node-exporter -n 5 (the 'failed to parse textfile' line names the exact line), then journalctl -u system-health-metrics -n 30. Fixes ride a deploy.";
                })
                (mkHttpCheck {
                  name = "CPU Thermal Alert";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*system_thermal_alert 0*)"
                  ];
                  alerts = discordAlert "CPU Tctl ≥ 95°C (k10temp) — the sustained-ceiling pre-crash signal of the thermal freeze lineage #8/#9/#11/#12 (98-99°C before the instant cuts). thermal-pstate-guard should already be throttling (guided mode); if temp keeps climbing, stop heavy work and check fans/ambient. Raw trend: system_cpu_temp_celsius + node_hwmon_temp_celsius in SigNoz.";
                })
                (mkHttpCheck {
                  name = "Boot Metrics";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*boot_phase_duration_seconds*)"
                    "[BODY] == pat(*boot_metrics_scrape_errors 0*)"
                  ];
                  alerts = discordAlert "Boot-duration metrics missing or erroring — boot regressions are invisible again (the pre-2026-10-12 state: a 14min boot waited for a human to run systemd-analyze). Check: systemctl status boot-metrics-emit + journalctl -u boot-metrics-emit -n 20 (systemd-analyze retry budget exhausted?).";
                })
                (mkHttpCheck {
                  name = "Boot Userspace Regression";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*boot_userspace_regression 0*)"
                  ];
                  alerts = discordAlert "This boot's USERSPACE phase exceeded 180s — the boot-path regression line (2026-10-12 fixes hold calm boots ≤~60s; the storm class runs 8-13min). Stays red until the next (good) boot by design. Check: boot_phase_duration_seconds per phase in SigNoz, systemd-analyze blame on the box; clickhouse recovery + llama-chat page-in are the usual suspects (storage.md relocation row).";
                })
                (mkHttpCheck {
                  name = "Boot Watchdog Reset";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*boot_reset_reason_watchdog 0*)"
                  ];
                  alerts = discordAlert "The CURRENT boot was a hardware-watchdog reset — a freeze-class death (15 of these in the 12 days to 2026-10-12, all crash-class, zero clean reboots since Oct 1). Stays red until the next clean boot by design — treat a red-with-no-new-page state as 'running on a corpse boot', not a new incident. Freeze family + autopsy index: docs/agents/stability.md.";
                })
              ]
              # Crush Daily / Dozzle / Overview checks moved to their owning
              # modules (services.integration.<name>.checks).
              ++ [
                (mkHttpCheck {
                  name = "Gatus";
                  group = "Monitoring";
                  url = "http://localhost:${toString cfg.port}";
                  interval = "5m";
                  # With native OIDC enabled, an unauthenticated probe is redirected
                  # to the IdP login (302/303) instead of 200. Accept any non-error
                  # status so the self-health check doesn't false-alarm.
                  conditions = if enableOidc then [ "[STATUS] < 400" ] else [ "[STATUS] == 200" ];
                })
                (mkHttpCheck {
                  name = "Textfile Collector Health";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "2m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nnode_textfile_scrape_error 0\n*)"
                  ];
                  alerts = discordAlert "node_exporter textfile collector has parse errors — ALL textfile metrics (system_health, psi, nvme, btrfs, niri) are being silently dropped. Check each .prom file in /var/lib/prometheus-node-exporter/textfile_collectors/ for invalid syntax (e.g. [not set] poison values, bare lines). This is a meta-check: when it fires, 14+ Gatus checks go permanently RED because their underlying metrics vanish.";
                })
                (mkHttpCheck {
                  name = "Storage Collector Health";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "1m";
                  # Line-anchored VALUE form: fails when the health gauge
                  # degrades past 0 (warn/fail/unknown) OR when the line is
                  # absent entirely (daemon dead, textfile stale/vanished —
                  # node_exporter serves the last scrape forever, so absence
                  # needs its own canary; the 2026-09-18/19 IO audit runs on
                  # this record).
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nstorage_collector_health 0\n*)"
                  ];
                  alerts = discordAlert "storage-collector unhealthy (health gauge != 0) or its textfile vanished — filesystem capacity + IO gauge observability is DOWN and the verify timer just lost its subject. Check: systemctl status storage-collector storage-collector-verify.timer; journalctl -u storage-collector -n 30; ls -la /var/lib/prometheus-node-exporter/textfile_collectors/storage-collector.prom";
                })
              ]
              # PapDashboard ingest freshness (2026-11-09): the 11-07 window
              # sat ingest REFUSED all day and the only signal was per-alert
              # "Failed to send" gatus journal lines — the alerting channel
              # to papdashboard IS the thing that died, so its own alerts
              # cannot report it. These textfile gauges break the circle:
              # reachable (direct TCP, dead ≠ quiet) + last-ok timestamp
              # (unbounded journal window, survives quiet periods).
              # Deliberately Discord-only: when this fires, the papdashboard
              # ingest provider is down and every custom-provider send fails.
              ++ lib.optionals papIngestEnabled [
                (mkHttpCheck {
                  name = "PapDashboard Ingest";
                  group = "Monitoring";
                  url = "http://localhost:${toString nodePort}/metrics";
                  interval = "60s";
                  # Line-anchored VALUE forms (phantom-green fix, the
                  # storage_collector_health idiom): the reachable gauge's own
                  # HELP comment contains "reachable 1 when…", so a bare
                  # pat(*reachable 1*) stays green even at 0.
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nsystem_papdashboard_ingest_reachable 1\n*)"
                    "[BODY] == pat(*\nsystem_papdashboard_ingest_scrape_errors 0\n*)"
                    "[BODY] == pat(*\nsystem_papdashboard_ingest_last_ok_timestamp *)"
                  ];
                  alerts = discordAlert "PapDashboard ingest (localhost:${toString ports.papdashboard}) is REFUSED/DARK or its freshness textfile broke — every gatus alert->papdashboard custom-provider send is being dropped (gatus journal shows 'Failed to send ... connection refused'). Dashboard pages/alerts go stale until papdashboard recovers. Check: systemctl status papdashboard; journalctl -u papdashboard -n 30; SigNoz trend: system_papdashboard_ingest_last_ok_timestamp / system_papdashboard_ingest_reachable.";
                })
              ]
              # T-007: the relay gate sits on every Discord alert's path —
              # its death means gatus keeps evaluating but every send
              # fails silently (gatus does not retry provider sends).
              # Coverage is split: unit DEATH pages via the systemd
              # onFailureP0 hook (independent path); a WEDGED-but-running
              # relay is caught here — but this check's own Discord alert
              # rides the dead relay, so wedged-relay paging comes only
              # from the papdashboard ingest leg (custom provider posts
              # direct-to-localhost, bypassing the relay — when papdashboard
              # is enabled) plus the red dashboard state.
              ++ lib.optionals relayEnabled [
                (mkHttpCheck {
                  name = "Gatus Alert Relay";
                  group = "Monitoring";
                  url = "http://127.0.0.1:${toString relayPort}/healthz";
                  interval = "2m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*forwarded*)"
                  ];
                  alerts = discordAlert "Gatus Discord alert relay down or wedged — all gatus Discord alerts are being DROPPED while it is dead (gatus does not retry webhook sends; the queue is in-memory and dies with it). Check: systemctl status gatus-alert-relay, journalctl -u gatus-alert-relay -n 30 (relay decision= lines).";
                })
              ]
              ++ map mkWebsiteCheck ossWebsites
              ++ netbirdControlPlaneChecks
              ++ dnsFailoverChecks
              ++ mailChecks
              ++ onpremChecks
              ++ broadwellChecks
              ++ cvChecks
              # PostgreSQL and Redis speak no HTTP. With services.infra-health
              # enabled its registry entry owns both checks (SSLRequest and
              # PING through the bridge, every instance). Without the bridge
              # Redis falls back to a bare TCP connect on the Immich instance
              # and PostgreSQL has no check.
              ++ lib.optionals (!infraHealthEnabled) [
                {
                  name = "Redis";
                  group = "Infrastructure";
                  url = "tcp://127.0.0.1:${toString ports.redis}";
                  interval = "60s";
                  conditions = [ "[CONNECTED] == true" ];
                  alerts = discordAlert "Redis down — Immich ML pipeline and caching broken";
                }
              ]
              # Registry fan-out (services.integration.<name>.checks) — inside
              # the withPapIngest pass so registry endpoints get the
              # PapDashboard ingest alert appended like every built-in one.
              ++ cfg.extraEndpoints
            );
          };
        };

        systemd.services.gatus =
          let
            oidcGate = mkOidcGate {
              inherit pkgs domain;
              serviceName = "gatus";
              includeProvision = true;
            };
          in
          {
            # late-applications (2026-10-26 ordering-cycle class fix; mkForce
            # over the nixpkgs gatus module's multi-user default).
            wantedBy = lib.mkForce [ "late-applications.target" ];
            onFailure = onFailureP0;
            after = [
              "network-online.target"
              "dnsblockd.service"
            ]
            ++ lib.optionals enableOidc oidcGate.after;
            wants = [
              "network-online.target"
              "dnsblockd.service"
            ]
            ++ lib.optionals enableOidc oidcGate.wants;
            serviceConfig = lib.mkMerge [
              (harden {
                MemoryMax = "512M";
                ReadWritePaths = [ "/var/lib/gatus" ];
              })
              (serviceDefaults { Restart = "on-failure"; })
              {
                ExecStartPre = [
                  "+${lib.getExe checkGatusEnv}"
                  "${lib.getExe gatusOidcEnv}"
                ]
                ++ lib.optionals enableOidc oidcGate.serviceConfig.ExecStartPre;
                # Must exceed the 300s OIDC gate budget (slow-boot dnsblockd)
                TimeoutStartSec = "6min";
                RuntimeDirectory = "gatus";
                # Quiets the per-check INFO spam (see the settings comment):
                # WARN keeps failures + state transitions. Env var is the ONLY
                # runtime-verified mechanism in gatus 5.36.
                Environment = [ "GATUS_LOG_LEVEL=WARN" ];
                LoadCredential = lib.optional enableOidc "gatus-oidc-secret:${clientSecretPath}";
                # Compose the full EnvironmentFile list: the sops template
                # (DISCORD_WEBHOOK_URL) plus the runtime-generated OIDC secret file
                # (the '-' prefix makes a missing file non-fatal when OIDC is off).
                EnvironmentFile = lib.mkForce [
                  config.sops.templates."gatus-env".path
                  "-/run/gatus/oidc.env"
                ];
              }
            ];
          };

        # Service-integration registry entry: the status vHost (Layer 1 — native
        # OIDC via the security.oidc block above; forward-auth would
        # double-auth), unit-state monitoring, the OIDC client
        # registration, and the dashboard homepage tile. The gatus
        # self-check and the Textfile Collector Health meta-check stay
        # in the core endpoint list below.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          gatus = {
            inherit (cfg) enable;
            subdomain = "status";
            inherit (cfg) port;
            vHost.layer = "plain";
            monitored = true;
            oidc = {
              # Callback path is fixed upstream at /authorization-code/callback.
              name = "Gatus";
              clientId = "gatus";
              launchURL = "https://status.${domain}";
              callbackURLs = [ "https://status.${domain}/authorization-code/callback" ];
            };
            homepage = {
              name = "Gatus";
              group = "Monitoring";
              description = "Uptime & Health Check Dashboard";
              icon = "gatus.png";
            };
          };
        };
      };
    };
}
