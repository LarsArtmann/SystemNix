# Runbook: docs/services/mail-relay.md
# Central outbound mail relay: a Postfix NULL CLIENT on loopback. Every local
# service (paperless, forgejo, system cron) submits unauthenticated to
# 127.0.0.1:25; Postfix relays everything through ONE authenticated upstream
# submission endpoint whose credential lives in sops. Consumer services never
# hold the upstream credential, and outbound mail queues locally (deferred,
# retried) when the provider hiccups instead of erroring in each app.
#
# WHY a relay instead of per-app SMTP credentials: one sops secret to rotate,
# provider rejections visible in one mailq, and no app-level retry storms.
# WHY not direct-to-MX: evo-x2 is a residential host with no rDNS — every
# provider rejects direct port-25 delivery, so an authenticated submission
# relay (587/465) is the only working outbound path.
#
# From-address rewriting: the upstream provider only accepts senders on a
# verified domain, so locally-generated addresses (root@evo-x2.home.lan,
# cron output) are rewritten to fromAddress via smtp_generic_maps, and
# root/postmaster aliases point at fromAddress directly.
#
# GO-LIVE (placeholder pattern, like google-sync/inboxclean): the sops file
# ships with a placeholder password. Replace it interactively and restart:
#   sudo sops platforms/nixos/secrets/mail-relay.yaml   # set mail_relay_password
#   sudo systemctl restart postfix
_: {
  flake.nixosModules.mail-relay =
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
        ioTier
        mkStateDir
        onFailure
        ports
        serviceOneshotDefaults
        ;

      cfg = config.services.mail-relay;
      hostName = config.networking.hostName;
      domain = config.networking.domain;

      # Sender rewriting for locally-generated mail. Applied by the relay
      # client to BOTH envelope and headers on delivery. Covers the bare
      # hostname, the FQDN, and the bare domain — myorigin forms differ per
      # entry point (cron uses the FQDN, some tools use the bare host).
      genericMap = pkgs.writeText "postfix-generic-map" ''
        @${hostName} ${cfg.fromAddress}
        @${hostName}.${domain} ${cfg.fromAddress}
        @${domain} ${cfg.fromAddress}
      '';

      # texthash (NOT hash:): reads the sops-rendered file directly at lookup
      # time — no postmap step, which would never re-run on secret rotation
      # (postfix-setup is a RemainAfterExit oneshot that only re-runs when
      # its own unit definition changes). The smtp client daemon runs as
      # mail_owner (postfix, unchrooted in the NixOS module — master.cf
      # renders "-" = no chroot), so the template is postfix-owned 0400.
      # saslRenderedPath is the SINGLE SOURCE OF TRUTH: postfix's texthash
      # lookup AND the metrics collector's credential probe must read the
      # same file. Never copy the path into a literal — the real sops-nix
      # renders under /run/secrets/rendered, and a hand-written
      # /run/secrets-rendered literal (2026-09-02..06 incident) probed a
      # path that does not exist and flagged the credential missing on
      # every run.
      saslRenderedPath = config.sops.templates."mail-relay-sasl".path;
      saslPasswordMap = "texthash:${saslRenderedPath}";

      # RECIPIENT rewriting for system mail. aliases(5) — what rootAlias
      # feeds — only applies in local(8) delivery, and a null client has
      # mydestination="" so local(8) never runs: root@host mail would relay
      # verbatim and die at the provider as an unroutable recipient. The
      # recipient canonical map rewrites at CLEANUP time (before queuing),
      # so root@/postmaster@ on this host (bare, FQDN, and domain forms)
      # reach systemAlias as a real routable mailbox.
      recipientCanonicalMap = pkgs.writeText "postfix-canonical-recipient" ''
        @${hostName} ${systemAlias}
        @${hostName}.${domain} ${systemAlias}
        @${domain} ${systemAlias}
      '';

      # System mail (root@, postmaster@, cron output) recipient: the explicit
      # option, defaulting to fromAddress — a null client has no local
      # delivery, so unaliased root mail would be rejected by the provider as
      # an invalid recipient instead of reaching anyone.
      systemAlias = if cfg.systemMailRecipient == null then cfg.fromAddress else cfg.systemMailRecipient;

      textfileDir = "/var/lib/prometheus-node-exporter/textfile_collectors";

      canaryStateDir = "/var/lib/mail-relay-canary";

      # The canary gauges (2026-12-26) come from a script of their own, so
      # the same code runs in the fixture selftest and in the collector.
      canaryMetricsCall = lib.optionalString cfg.canary.enable ''
        "${pkgs.bash}/bin/bash" "${../../../scripts/mail-relay-canary-metrics.sh}" "${canaryStateDir}" ${toString cfg.canary.maxAgeSeconds}
      '';

      mailRelayMetrics = pkgs.writeShellApplication {
        name = "mail-relay-metrics";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.jq
          pkgs.gnugrep
          pkgs.postfix
          pkgs.bash
        ];
        text = ''
          OUT="${textfileDir}/mail-relay.prom"
          mkdir -p "${textfileDir}"
          # Unique tmp per run (mktemp): a fixed .tmp name collides with stale
          # foreign-owned leftovers, and in this sticky 1777 dir NOBODY can
          # rename over a file owned by someone else without CAP_FOWNER —
          # including "root" under harden{} (all capabilities stripped). Live
          # 2026-09-02..06: the last root-era run left a root-owned prom and
          # every postfix-user run failed at mv (845+ failures, Gatus Queue
          # red for 4 days). mktemp + the unit's CAP_FOWNER (niri 2026-09-05
          # pattern) make the swap self-healing.
          TMP="$(mktemp "${textfileDir}/mail-relay.prom.XXXXXX")"
          chmod 644 "$TMP"
          trap 'rm -f "$TMP"' EXIT

          errors=0
          queue=-1
          placeholder=1

          # Credential state (fail-closed): the rendered SASL map must exist,
          # be readable, and NOT carry the PLACEHOLDER go-live marker. A
          # missing file means sops never rendered it — same operational
          # state as a placeholder (every send will fail).
          sasl="${saslRenderedPath}"
          if [ -r "$sasl" ]; then
            if timeout 5 grep -q "PLACEHOLDER" "$sasl"; then
              placeholder=1
            else
              placeholder=0
            fi
          else
            echo "mail-relay-metrics: rendered SASL map $sasl missing or unreadable" >&2
            placeholder=1
          fi

          # Queue depth via the JSON queue report (one object per message;
          # empty queue prints nothing and jq -s 'length' yields 0).
          queue_json=""
          if ! queue_json=$(timeout 15 postqueue -j 2>/dev/null); then
            echo "mail-relay-metrics: postqueue -j failed (postfix down or queue unreadable)" >&2
            errors=1
          fi
          parsed=$(printf '%s' "$queue_json" | timeout 10 jq -s 'length' 2>/dev/null) || parsed=""
          if [ -n "$parsed" ]; then
            queue=$parsed
          else
            errors=1
          fi

          over=0
          if [ "$queue" -ge ${toString cfg.queueAlertThreshold} ] 2>/dev/null; then
            over=1
          fi

          {
            echo "# HELP mail_relay_queue_messages Deferred and active messages in the postfix queue"
            echo "# TYPE mail_relay_queue_messages gauge"
            echo "mail_relay_queue_messages $queue"
            echo "# HELP mail_relay_queue_over_threshold 1 when the queue depth crossed the alert threshold"
            echo "# TYPE mail_relay_queue_over_threshold gauge"
            echo "mail_relay_queue_over_threshold $over"
            echo "# HELP mail_relay_credential_placeholder 1 while the upstream credential is missing or still the go-live placeholder"
            echo "# TYPE mail_relay_credential_placeholder gauge"
            echo "mail_relay_credential_placeholder $placeholder"
            echo "# HELP mail_relay_scrape_errors 1 when any probe in this scrape failed"
            echo "# TYPE mail_relay_scrape_errors gauge"
            echo "mail_relay_scrape_errors $errors"
            ${canaryMetricsCall}
          } > "$TMP"
          mv "$TMP" "$OUT"

          echo "mail-relay-metrics: queue=$queue over=$over placeholder=$placeholder errors=$errors"
        '';
      };
    in
    {
      options.services.mail-relay = {
        enable = lib.mkEnableOption "central outbound mail relay (Postfix null client on loopback → authenticated upstream submission)";

        relayHost = lib.mkOption {
          type = lib.types.str;
          default = "smtp.resend.com";
          description = "Upstream submission host to relay all outbound mail through";
        };

        relayPort = lib.mkOption {
          type = lib.types.port;
          default = 587;
          description = "Upstream submission port (587 = STARTTLS, mandatory via smtp_tls_security_level=encrypt)";
        };

        smtpUsername = lib.mkOption {
          type = lib.types.str;
          default = "resend";
          description = "SASL username for the upstream submission endpoint (Resend's SMTP username is the literal string ''resend''; the password is the API key from sops mail_relay_password)";
        };

        fromAddress = lib.mkOption {
          type = lib.types.str;
          default = "noreply@larsartmann.cloud";
          description = ''
            From address for all relayed mail. MUST be on a domain the upstream
            provider has verified (Resend rejects other senders). Until
            larsartmann.cloud is added + DNS-verified in the Resend dashboard
            (SPF/DKIM records), sends from this address are rejected and defer
            in the local queue — the Mail Relay Queue check surfaces that as
            the pending go-live step.
          '';
        };

        systemMailRecipient = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = ''
            Where system mail (root@, postmaster@, cron output) is delivered.
            Defaults to fromAddress — root/postmaster aliases point there, so
            cron failures land in the provider inbox instead of vanishing into
            a local mailbox that nobody reads on a null client.
          '';
        };

        queueAlertThreshold = lib.mkOption {
          type = lib.types.ints.positive;
          default = 5;
          description = ''
            Deferred-queue depth at which mail_relay_queue_over_threshold flips
            to 1 (the Gatus "Mail Relay Queue" check alerts). With the
            PLACEHOLDER credential still set, the first few user-triggered
            sends (paperless share link, forgejo notification) cross this and
            surface the pending go-live instead of failing silently forever.
          '';
        };

        canary = {
          enable = lib.mkEnableOption "the weekly relay canary (one mail a week through the relay, a staleness gauge and the Gatus check \"Mail Relay Canary\")";

          fromAddress = lib.mkOption {
            type = lib.types.str;
            default = cfg.fromAddress;
            description = ''
              Envelope and header sender of the canary. The relay's own
              fromAddress by default; a host whose real senders use another
              identity sets theirs, so the canary proves the path its mail
              takes (the provider verifies each from-domain on its own).
            '';
          };

          recipient = lib.mkOption {
            type = lib.types.str;
            default = systemAlias;
            description = "Recipient of the canary: where this host's system mail goes by default.";
          };

          maxAgeSeconds = lib.mkOption {
            type = lib.types.ints.positive;
            default = 691200;
            description = "Age of the last accepted canary past which mail_relay_canary_stale reads 1 (8 days: the week between two runs plus a day).";
          };

          calendar = lib.mkOption {
            type = lib.types.str;
            description = "OnCalendar of the canary timer.";
            default = "weekly";
          };
        };
      };

      config = lib.mkIf cfg.enable {
        services.postfix = {
          enable = true;

          settings.main = {
            # Null client: listen on loopback only, deliver NOTHING locally —
            # every recipient goes out via relayhost.
            myhostname = "${hostName}.${domain}";
            mydomain = domain;
            myorigin = "$myhostname";
            mydestination = "";
            inet_interfaces = "loopback-only";
            mynetworks = [ "127.0.0.0/8" ];

            relayhost = [ "[${cfg.relayHost}]:${toString cfg.relayPort}" ];

            # Upstream authentication (credential from sops via texthash map)
            smtp_sasl_auth_enable = true;
            smtp_sasl_password_maps = saslPasswordMap;
            smtp_sasl_security_options = "noanonymous";

            # Submission endpoints require TLS; encrypt = mandatory and
            # verified against the system CA store.
            smtp_tls_security_level = "encrypt";
            smtp_tls_CAfile = "/etc/ssl/certs/ca-certificates.crt";

            # Rewrite local senders to the verified fromAddress
            smtp_generic_maps = "texthash:${genericMap}";

            # Rewrite system recipients (root@, postmaster@) to a routable
            # mailbox — see recipientCanonicalMap above.
            recipient_canonical_maps = "texthash:${recipientCanonicalMap}";
          };

          # System mail lands in the operator inbox, not a nonexistent local
          # mailbox (see systemAlias above).
          rootAlias = systemAlias;
          postmasterAlias = systemAlias;
        };

        # The nixpkgs postfix module has NO restartTriggers: a config change
        # re-links main.cf in /var/lib/postfix/conf (postfix-setup re-runs)
        # but the RUNNING master keeps the old config. Stamp the settings
        # into a store path so switch-to-configuration restarts postfix when
        # (and only when) its configuration actually changes. Secret rotation
        # is covered separately by the sops template's restartUnits.
        systemd.services.postfix = {
          inherit onFailure;
          restartTriggers = [
            (pkgs.writeText "postfix-config-stamp" (
              builtins.toJSON {
                inherit (cfg)
                  relayHost
                  relayPort
                  smtpUsername
                  fromAddress
                  ;
                main = config.services.postfix.settings.main;
              }
            ))
          ];
          serviceConfig = lib.mkMerge [
            # Layer on top of the module's own hardening — NEVER via `//`,
            # which would discard its ProtectSystem/CapabilityBoundingSet.
            ioTier.service
          ];
        };

        # Queue + credential textfile collector for node_exporter. A null
        # client's failure mode is INVISIBLE by design: sends fail at the app
        # (or defer silently) while postfix liveness stays green — the exact
        # phantom-green class this repo's monitoring doctrine exists for.
        # Emits (fail-closed, the file is written on EVERY run):
        #   mail_relay_queue_messages            deferred+active queue depth
        #   mail_relay_queue_over_threshold      1 when depth >= queueAlertThreshold
        #   mail_relay_credential_placeholder    1 while the rendered SASL map
        #                                        is missing or still carries
        #                                        the PLACEHOLDER go-live marker
        #   mail_relay_scrape_errors             1 when any probe failed (values
        #                                        then reflect best-effort reads)
        systemd.services.mail-relay-metrics = {
          description = "Mail relay queue/credential textfile collector";
          inherit onFailure;
          after = [ "postfix.service" ];
          serviceConfig = lib.mkMerge [
            (harden { MemoryMax = "64M"; })
            (serviceOneshotDefaults { })
            {
              Type = "oneshot";
              ExecStart = lib.getExe mailRelayMetrics;
              ReadWritePaths = [ textfileDir ];
              # postqueue is timeout-bounded inside; this is the hard ceiling
              TimeoutStartSec = "1min";
              # Run AS the postfix user. Root under harden{}'s empty
              # CapabilityBoundingSet has NO DAC bypass: it cannot read the
              # postfix-owned 0400 SASL map nor connect to the postfix-owned
              # showq socket (both fail with EACCES — VM-test-proven). The
              # postfix user reads both natively. Least privilege, with ONE
              # cap: CAP_FOWNER — in the sticky 1777 textfile dir, renaming
              # over a prom left by another era's run (root-owned, live
              # 2026-09-02..06 outage) needs it, and mktemp-unique tmps make
              # every write a fresh inode so the swap self-heals.
              # AmbientCapabilities (NOT just the bounding set!): a non-root
              # User= starts with an EMPTY capability set — the bounding set
              # only LIMITS what root could keep. VM-test-caught: bounding
              # alone still EPERM'd the mv (the regression step replays the
              # exact incident inside the test).
              User = config.services.postfix.user;
              AmbientCapabilities = "CAP_FOWNER";
              CapabilityBoundingSet = "CAP_FOWNER";
            }
          ];
        };

        systemd.timers.mail-relay-metrics = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "30s";
            OnUnitActiveSec = "5min";
          };
        };

        # The weekly canary (services.mail-relay.canary, 2026-12-26): one mail
        # through the client path every other sender uses. The bounce rule
        # pages only when something is sent, so a relay with no organic
        # traffic stayed silent while broken (read 2026-12-22: no accepted
        # send since at least 2026-11-22, nothing red). Root for the journal
        # (the verdict exists nowhere else); the state is world-readable
        # because the postfix-user metrics collector above reads it.
        systemd.services.mail-relay-canary = lib.mkIf cfg.canary.enable {
          description = "Weekly canary mail through the relay";
          inherit onFailure;
          after = [ "postfix.service" ];
          wants = [ "postfix.service" ];
          path = [
            pkgs.systemd
            pkgs.curl
            pkgs.gnugrep
            pkgs.gawk
            pkgs.coreutils
          ];
          serviceConfig = lib.mkMerge [
            (harden { MemoryMax = "128M"; })
            (serviceOneshotDefaults { })
            {
              Type = "oneshot";
              User = "root";
              StateDirectory = "mail-relay-canary";
              StateDirectoryMode = "0755";
              TimeoutStartSec = "5min";
            }
          ];
          script = ''
            FROM="${cfg.canary.fromAddress}" \
            RCPT="${cfg.canary.recipient}" \
            SMTP_PORT=${toString ports.mail-relay} \
            MYORIGIN="${hostName}.${domain}" \
            WAIT_SECONDS=90 \
            exec ${pkgs.bash}/bin/bash ${../../../scripts/mail-relay-canary.sh}
          '';
        };

        systemd.timers.mail-relay-canary = lib.mkIf cfg.canary.enable {
          description = "One canary mail through the relay every week";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = cfg.canary.calendar;
            Persistent = true;
            RandomizedDelaySec = "30min";
          };
        };

        systemd.tmpfiles.rules = [ (mkStateDir textfileDir "1777" "nobody" "nogroup") ];

        # Service-integration registry entry: the three Gatus checks (SMTP
        # TCP, postfix unit state, queue depth) and system-health monitoring
        # of the postfix unit (moved out of monitoredServices' default list;
        # the unit name differs from the entry name — postfix is the null
        # client's real unit). Replaces rows in gatus-config.nix.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          mail-relay = {
            inherit (cfg) enable;
            unit = "postfix";
            vHost.layer = "none";
            monitored = true;
            checks = [
              {
                # SMTP is not HTTP — plain TCP connect proves the null
                # client accepts submissions (loopback, so no auth probe
                # would even be possible). Follows the TaskChampion /
                # DNS-Resolver-TCP raw-check shape.
                name = "Mail Relay (SMTP)";
                group = "Infrastructure";
                url = "tcp://127.0.0.1:${toString ports.mail-relay}";
                interval = "60s";
                conditions = [ "[CONNECTED] == true" ];
                alert = "Mail relay down — outbound email is broken (paperless share links, forgejo notifications, system/cron mail queue locally). Check: systemctl status postfix, mailq, journalctl -u postfix -n 50";
              }
              {
                # Second layer: postfix liveness from the system-health
                # collector (catches failed/crash-loop states even when
                # the socket is briefly answering). Same shape as the
                # fastflowlm/hermes service-state checks.
                name = "Mail Relay Service";
                group = "Infrastructure";
                url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_service_state_failed{service=\"postfix\"} 0*)"
                  "[BODY] == pat(*system_service_start_limit_hit{service=\"postfix\"} 0*)"
                ];
                alert = "postfix failed or in start-limit crash-loop — outbound mail halted. Check: journalctl -u postfix -n 50, journalctl -u postfix-setup -n 30, sasl credential in /run/secrets/rendered/mail-relay-sasl (placeholder value = every send defers)";
              }
              {
                # Third layer: the mail-relay-metrics collector's queue
                # state. A deferred queue is the silent failure mode of a
                # null client — postfix stays "active", the SMTP socket
                # answers, and every send quietly parks in mailq. While the
                # sops credential is still the PLACEHOLDER, the first few
                # user-triggered sends cross queueAlertThreshold and this
                # check fires as the pending go-live signal; after the real
                # Resend key + verified larsartmann.cloud land, a firing
                # check can mean two things: genuine upstream rejections
                # (provider outage, expired key, unverified sender), or a
                # node_exporter scrape that outran its 15s budget in an I/O
                # storm while the relay itself was healthy.
                name = "Mail Relay Queue";
                group = "Infrastructure";
                url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                interval = "2m";
                client.timeout = "15s";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*mail_relay_scrape_errors 0*)"
                  "[BODY] == pat(*mail_relay_queue_over_threshold 0*)"
                  "[BODY] == pat(*mail_relay_queue_messages*)"
                  "[BODY] == pat(*mail_relay_credential_placeholder*)"
                ];
                alert = "Mail Relay Queue check failed, one of two causes. (1) Scrape timeout: the node_exporter /metrics scrape outran its 15s budget during an I/O storm and the relay itself is fine; confirm from journalctl -u mail-relay-metrics (queue=0 means healthy) and node_exporter broken-pipe lines, then re-check once the storm is over. (2) Queue really backed up: sends are deferring (go-live: sops mail_relay_password is still the PLACEHOLDER and/or larsartmann.cloud is not yet verified in Resend; live: provider rejecting; check mailq + journalctl -u postfix -n 50 for the remote server reply).";
              }
            ]
            ++ lib.optionals cfg.canary.enable [
              {
                # Fourth layer (2026-12-26): the weekly canary. The bounce
                # rule pages only when something is sent, so a relay with no
                # organic traffic stayed silent while broken (no accepted
                # send from 2026-11-22 on and nothing red). The staleness
                # gauge fails this check once a canary ran and none was
                # accepted within canary.maxAgeSeconds.
                name = "Mail Relay Canary";
                group = "Infrastructure";
                url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                interval = "5m";
                client.timeout = "15s";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*mail_relay_canary_stale 0*)"
                  "[BODY] == pat(*mail_relay_canary_last_run_epoch*)"
                ];
                alert = "Mail Relay Canary check failed: the weekly canary was not accepted by the relay, or the collector that reads its state stopped. Check: cat /var/lib/mail-relay-canary/last-verdict /var/lib/mail-relay-canary/last-detail (the relay's own answer), journalctl -u mail-relay-canary -n 30, journalctl -u postfix -n 50, then docs/services/mail-relay.md. A red check before any canary ran is the collector: journalctl -u mail-relay-metrics -n 20";
              }
            ];
          };
        };
      };
    };
}
