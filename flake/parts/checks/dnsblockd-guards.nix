# Behavioral negative test for the dnsblockd readiness gate (2026-10-28
# review issue #2 / plan step F01d).
#
# WHY this exists: until 2026-10-28 the gate grepped `ss -ltn` for the BLOCK
# PAGE port (:80, TCP only) while its own comment, its budget rationale and
# two queue rows all described "the :53 listener". Intent and code disagreed
# for weeks because nothing executed the check against a fixture — the only
# evidence was a green start job, which a proxy port satisfies just as well.
#
# The gate now probes `ports.dns-blocker` over UDP+TCP. This check runs the
# REAL deployed script (taken from the evo-x2 unit's ExecStartPost, so a
# refactor that stops installing the gate fails here) against five fixture
# listener maps:
#
#   :80 only (tcp+udp)      -> FAIL   the old wrong-port proof, now impossible
#   :5355 only              -> FAIL   suffix matching must not accept :5355
#   :53 tcp + udp           -> PASS   the healthy contract
#   :53 udp only            -> PASS + WARNING (degraded, not dead: a start-job
#                                       failure would restart-churn the sole
#                                       resolver — the outage class the gate
#                                       exists to prevent)
#   probe unavailable       -> PASS + WARNING (fail OPEN: a monitoring blind
#                                       spot must never kill DNS)
#
# Budget is injected as 2s (test seam) so a failing leg costs seconds, not the
# production 300s. The seam is documented at the script; the unit inherits no
# ambient environment, so production always resolves the defaults.
{ inputs, root, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      system,
      ...
    }:
    lib.mkIf (system == "x86_64-linux") {
      checks.dnsblockd-readiness-gate =
        let
          unit = inputs.self.nixosConfigurations.evo-x2.config.systemd.services.dnsblockd.serviceConfig;
          gate = builtins.head unit.ExecStartPost;

          # Listener maps in `ss -ltnuH` shape: netid state recv send local peer.
          fakeSs = body: pkgs.writeShellScript "fake-ss" body;
          onlyBlockPage = fakeSs ''
            printf '%s\n' "tcp LISTEN 0 4096 *:80 *:*" "udp UNCONN 0 0 *:80 *:*"
          '';
          onlyNeighbourPort = fakeSs ''
            printf '%s\n' "tcp LISTEN 0 4096 *:5355 *:*" "udp UNCONN 0 0 *:5355 *:*"
          '';
          healthy = fakeSs ''
            printf '%s\n' "tcp LISTEN 0 4096 *:53 *:*" "udp UNCONN 0 0 *:53 *:*"
          '';
          udpOnly = fakeSs ''
            printf '%s\n' "udp UNCONN 0 0 *:53 *:*"
          '';
          probeBroken = fakeSs ''
            echo "ss: cannot open socket" >&2
            exit 1
          '';
        in
        pkgs.runCommand "dnsblockd-readiness-gate-selftest" { } ''
          work="$PWD"
          fail() {
            echo "FAIL: $*" >&2
            exit 1
          }

          # expect <leg-name> <want-rc> <fake-ss>
          expect() {
            local name="$1" want="$2" fake="$3" rc
            set +e
            DNSBLOCKD_LISTENER_WAIT_BUDGET=2 \
              DNSBLOCKD_LISTENER_WAIT_SS="$fake" \
              ${gate} >"$work/$name.out" 2>"$work/$name.err"
            rc=$?
            set -e
            [ "$rc" -eq "$want" ] || fail "$name: exit $rc, want $want. stderr: $(cat "$work/$name.err")"
          }

          expect blockpage-only 1 ${onlyBlockPage}
          grep -q 'ERROR: no :53 listener' "$work/blockpage-only.err" \
            || fail "blockpage-only: the failure must name the DNS port (:53), got: $(cat "$work/blockpage-only.err")"
          grep -q 'startup phase complete' "$work/blockpage-only.err" \
            || fail "blockpage-only: the error lost its journal discriminator"

          expect neighbour-port-only 1 ${onlyNeighbourPort}

          expect healthy 0 ${healthy}
          [ -s "$work/healthy.err" ] && fail "healthy: unexpected stderr: $(cat "$work/healthy.err")"

          expect udp-only 0 ${udpOnly}
          grep -q 'one transport only' "$work/udp-only.err" \
            || fail "udp-only: a single-transport resolver must WARN, got: $(cat "$work/udp-only.err")"

          expect probe-broken 0 ${probeBroken}
          grep -q 'ss probe unavailable' "$work/probe-broken.err" \
            || fail "probe-broken: a missing ss must fail OPEN with a warning"

          touch "$out"
          echo "dnsblockd readiness gate: 5/5 legs passed (2 negative, 3 positive)"
        '';

      # CA-parity fixture selftest (post-deploy §22, 2026-10-28 plan T02).
      # Runs the SAME scripts/lib/ca-parity-smoke.sh prod sources — never a
      # drifted copy — against REAL openssl-generated certificates, so a change
      # in openssl's subject/fingerprint formatting breaks here instead of
      # silently weakening the live guard. Live, both CAs agree; the FAIL
      # branches have no rehearsal path that does not deliberately break real
      # browser trust, so this is the only exercise they get.
      checks.dnsblockd-ca-parity-selftest =
        pkgs.runCommand "dnsblockd-ca-parity-selftest"
          {
            nativeBuildInputs = [ pkgs.openssl ];
          }
          ''
            scratch=$(mktemp -d)
            mkdir -p "$scratch/scripts/lib"
            cp ${root}/scripts/test-ca-parity-smoke.sh "$scratch/scripts/test-ca-parity-smoke.sh"
            cp ${root}/scripts/lib/ca-parity-smoke.sh "$scratch/scripts/lib/ca-parity-smoke.sh"
            ${pkgs.bash}/bin/bash "$scratch/scripts/test-ca-parity-smoke.sh"
            touch $out
          '';

      # Blocklist freshness gauge fixture selftest (2026-11-26): the per-list
      # staleness logic behind dnsblockd_blocklist_refresh_stale, driven
      # through the SAME script file the dnsblockd-otel-observer unit runs
      # (injected clock, so 30-day boundaries cost nothing). The last leg
      # builds the RENDERED observer and reads it: a refactor that drops the
      # helper call would leave the gauge at its "not stale" default forever.
      checks.dnsblockd-blocklist-freshness-selftest =
        let
          observer =
            inputs.self.nixosConfigurations.evo-x2.config.systemd.services.dnsblockd-otel-observer.serviceConfig.ExecStart;
        in
        pkgs.runCommand "dnsblockd-blocklist-freshness-selftest" { } ''
          scratch=$(mktemp -d)
          mkdir -p "$scratch/scripts/lib"
          cp ${root}/scripts/lib/blocklist-freshness.sh "$scratch/scripts/lib/blocklist-freshness.sh"
          cp ${root}/scripts/test-blocklist-freshness.sh "$scratch/scripts/test-blocklist-freshness.sh"
          ${pkgs.bash}/bin/bash "$scratch/scripts/test-blocklist-freshness.sh"
          grep -q 'dnsblockd-blocklist-freshness' ${observer} || {
            echo "the rendered dnsblockd-otel-observer no longer calls dnsblockd-blocklist-freshness" >&2
            exit 1
          }
          touch $out
        '';

      # Every blocklist fetch, built for real (2026-11-25 deploy bomb). A
      # wrong SRI hash in platforms/common/dns-blocklists.nix only ever
      # surfaced when a deploy's toplevel build reached the fetchurl
      # derivations: the nightly repair pass had committed six bad hashes
      # and nothing built them, so every deploy died for a day. Building
      # this proves the hashes BEFORE anything is committed:
      # scripts/dns-update.sh names it in its closing advice and the
      # dns-blocklist-drift workflow builds the same function before its
      # commit step.
      checks.blocklist-fetches = import (root + "/platforms/common/blocklist-fetches.nix") {
        inherit pkgs;
      };

      # The whole-TLD gate over the processed mapping (2026-12-19: the list row
      # `www.be` was stored as the key `be` and every `.be` name answered the
      # block IP). The gate runs in the mapping's own build, which a --no-build
      # walk never reaches, so this check drives the REAL gate script with the
      # REAL processor over tiny fixture lists:
      #   wiring        : the mapping's builder text carries the gate script
      #                   (eval level: a refactor that drops the call fails here)
      #   parity        : rpi3-dns keeps the same allowlist (it builds the same
      #                   mapping from the same lists)
      #   allowlisted   : the rows the live lists carry (local, broadcasthost,
      #                   www.sex, www.xxx) pass the host's own allowlist
      #   planted row   : www.xx is stored as xx and fails the gate, named with
      #                   its list
      #   allowlist gap : the same mapping against an allowlist without `local`
      #                   fails naming local
      #   unreadable    : a mapping without a key is refused
      # Negative legs: scripts/negative-test-lints.sh, group dnssinglelabel.
      checks.dnsblockd-single-label-gate =
        let
          evo = inputs.self.nixosConfigurations.evo-x2.config;
          pi = inputs.self.nixosConfigurations.rpi3-dns.config;
          gate = ../../../scripts/lib/dns-blocker-single-label-gate.sh;
          hostKeys = evo.services.dns-blocker.singleLabelKeys;
          allowlistFile =
            name: keys:
            pkgs.writeText name (lib.concatLines (lib.mapAttrsToList (key: reason: "${key}\t${reason}") keys));
          allowlist = allowlistFile "fixture-allowlist.tsv" hostKeys;
          allowlistNoLocal = allowlistFile "fixture-allowlist-no-local.tsv" (
            lib.filterAttrs (key: _: key != "local") hostKeys
          );
          control = pkgs.writeText "fixture-control.txt" ''
            # one multi-label row and the rows without a dot the live lists carry
            0.0.0.0 example.com
            0.0.0.0 sub.example.org
            0.0.0.0 www.sex
            0.0.0.0 www.xxx
            local
            broadcasthost
          '';
          planted = pkgs.writeText "fixture-planted.txt" ''
            0.0.0.0 example.com
            0.0.0.0 www.xx
          '';
          mapping = evo.system.build.dnsBlockerMapping;
          mappingBuilder = mapping.drvAttrs.text or mapping.drvAttrs.buildCommand;
          # An attribute name cannot carry string context, and `toString` of a
          # path leaves it inside the flake source: interpolated, the script is
          # the single-file store path the module's builder carries.
          gatePath = builtins.unsafeDiscardStringContext "${gate}";
          checks = [
            {
              ok = builtins.elem gatePath (builtins.attrNames (builtins.getContext mappingBuilder));
              msg = "the build of the processed mapping no longer carries scripts/lib/dns-blocker-single-label-gate.sh: the whole-TLD gate is not wired (modules/nixos/services/dns-blocker.nix, processedBlocklist)";
            }
            {
              ok = hostKeys == pi.services.dns-blocker.singleLabelKeys;
              msg = "evo-x2 and rpi3-dns keep different services.dns-blocker.singleLabelKeys: both build the mapping from the same lists, so one of them fails its build on the keys of the other";
            }
            {
              ok = builtins.all (key: builtins.match "[a-z0-9]([a-z0-9-]*[a-z0-9])?" key != null) (
                builtins.attrNames hostKeys
              );
              msg = "services.dns-blocker.singleLabelKeys: every key must be one label without a dot";
            }
          ];
          failed = builtins.filter (c: !c.ok) checks;
        in
        if failed != [ ] then
          pkgs.runCommand "dnsblockd-single-label-gate" { } ''
            echo "dnsblockd single-label gate failures:"
            ${lib.concatStringsSep "\n" (map (c: "echo ' - ${c.msg}'") failed)}
            exit 1
          ''
        else
          pkgs.runCommand "dnsblockd-single-label-gate"
            {
              nativeBuildInputs = [
                pkgs.dnsblockd
                pkgs.jq
              ];
              script = gate;
              inherit
                allowlist
                allowlistNoLocal
                control
                planted
                ;
            }
            ''
              fail() { echo "FAIL dnsblockd-single-label-gate: $1"; exit 1; }
              process() {
                dnsblockd process 192.168.1.200 "$TMPDIR/whitelist.txt" "$TMPDIR/unbound.conf" "$TMPDIR/$1.json" "$2" fixture-list > "$TMPDIR/$1.log" 2>&1 \
                  || fail "the processor did not read $2: $(tail -3 "$TMPDIR/$1.log")"
              }
              gate() {
                bash "$script" "$TMPDIR/$1.json" "$2"
              }
              : > "$TMPDIR/whitelist.txt"

              process control "$control"
              keys=$(jq -r 'keys | join(" ")' "$TMPDIR/control.json")
              [ "$keys" = "broadcasthost example.com local sex sub.example.org xxx" ] \
                || fail "the processor stores other keys for the control list than the six expected: got $keys"
              gate control "$allowlist" || fail "the allowlist of the host refused the control mapping"

              process planted "$planted"
              if verdict=$(gate planted "$allowlist" 2>&1); then
                fail "the planted row www.xx passed the gate"
              fi
              grep -q "single-label-gate: 'xx' (list: fixture-list)" <<<"$verdict" \
                || fail "the gate failed on the planted row without naming it and its list: $verdict"

              if verdict=$(gate control "$allowlistNoLocal" 2>&1); then
                fail "an allowlist without local passed the control mapping"
              fi
              grep -q "single-label-gate: 'local' (list: fixture-list)" <<<"$verdict" \
                || fail "the gate failed on the missing allowlist entry without naming it: $verdict"

              echo '{}' > "$TMPDIR/none.json"
              if gate none "$allowlist" 2>/dev/null; then
                fail "a mapping without a key passed the gate"
              fi
              touch "$out"
            '';

      # Block-page listener contract (SystemNix issues #148 and #149, 2026-12-05).
      # Green on purpose, so its legs enforce: the dns-blocker-render fixture is
      # red until the gateway ruling and a leg inside it proves nothing.
      #   address answer : both hosts pin dnsBlockResponse "zero_ip", which is
      #                    upstream's name for the ADDRESS answer (blockIP),
      #                    never 0.0.0.0
      #   listener       : the REAL evo-x2 render listens on that answer, and
      #                    the dashboard stays on the loopback stats listener
      #   firewall       : rpi3-dns accepts blockPort and blockTLSPort (it bound
      #                    .151:80/443 and dropped both, 2026-12-04 to 2026-12-06), the
      #                    openFirewall opt-out removes them, and the opening
      #                    adds no port to the ruleset of evo-x2
      #   ghost listener : "nxdomain" warns that nothing reaches the listener
      checks.dnsblockd-block-listener =
        let
          evo = inputs.self.nixosConfigurations.evo-x2.config;
          rpi = inputs.self.nixosConfigurations.rpi3-dns.config;
          piBlocker = rpi.services.dns-blocker;
          inherit ((import ../../../lib/default.nix lib)) ports;
          # The null/off branch of the two telemetry switches, rendered through
          # evo-x2's OWN pkgs (extendModules keeps x86_64). The Pi's rendered
          # config file is an aarch64 derivation, so it cannot be realized in
          # this x86_64 check; the Pi side is pinned by eval legs instead.
          noTelemetry =
            (inputs.self.nixosConfigurations.evo-x2.extendModules {
              modules = [
                {
                  services.dns-blocker.otelEndpoint = lib.mkForce null;
                  services.dns-blocker.otelObserver.enable = lib.mkForce false;
                }
              ];
            }).config;
          firewallWithoutOpening =
            host:
            (inputs.self.nixosConfigurations.${host}.extendModules {
              modules = [ { services.dns-blocker.openFirewall = false; } ];
            }).config.networking.firewall.allowedTCPPorts;
          # The ghost-listener state: an address-less block answer sends no
          # client to the block page, and the module must say so.
          nxdomainWarnings =
            builtins.filter (w: lib.hasInfix "block-page listener" w)
              (inputs.self.nixosConfigurations.rpi3-dns.extendModules {
                modules = [
                  { services.dns-blocker.dnsBlockResponse = lib.mkForce "nxdomain"; }
                ];
              }).config.warnings;
          checks = [
            {
              ok =
                evo.services.dns-blocker.dnsBlockResponse == "zero_ip" && piBlocker.dnsBlockResponse == "zero_ip";
              msg = "both hosts must answer blocked names with their block IP (dnsBlockResponse zero_ip): it is the ADDRESS answer, and anything else leaves the block-page listener without traffic";
            }
            {
              ok =
                builtins.elem piBlocker.blockPort rpi.networking.firewall.allowedTCPPorts
                && builtins.elem piBlocker.blockTLSPort rpi.networking.firewall.allowedTCPPorts;
              msg = "rpi3-dns drops its own block-page listener: the firewall must accept blockPort and blockTLSPort, or the address blocked names resolve to answers nothing";
            }
            {
              ok =
                let
                  closed = firewallWithoutOpening "rpi3-dns";
                in
                !builtins.elem piBlocker.blockPort closed && !builtins.elem piBlocker.blockTLSPort closed;
              msg = "openFirewall = false must leave blockPort and blockTLSPort out of the firewall: the option has to change the render";
            }
            {
              ok = evo.networking.firewall.allowedTCPPorts == firewallWithoutOpening "evo-x2";
              msg = "the firewall opening added by the module changed the ruleset of evo-x2: the host already lists the block ports, so they must deduplicate into it and add no WAN-facing port";
            }
            {
              ok = nxdomainWarnings != [ ];
              msg = "dnsBlockResponse nxdomain must warn that nothing reaches the block-page listener (the ghost-listener state)";
            }
            {
              # 2026-12-07 measurements: the OTLP exporter goroutine held 1926
              # CPU ticks of the first 400 s of uptime against the main
              # goroutine's 2115, chasing a loopback collector that does not
              # exist (no steady-state share is claimed — the unit's CPU is
              # bursty), and the freshness observer costs 12.1 s wall / ~1.9 s
              # CPU / 8.8 MB of SD reads per minute writing a file whose textfile
              # collector is not enabled on this host.
              ok =
                piBlocker.otelEndpoint == null
                && !piBlocker.otelObserver.enable
                && !(rpi.systemd.services ? dnsblockd-otel-observer)
                && !(rpi.systemd.timers ? dnsblockd-otel-observer);
              msg = "rpi3-dns must pay for neither telemetry path: nothing listens on its ${toString ports.signoz-otlp-http} and its node_exporter runs without the textfile collector the observer writes for, so both switches stay off (otelEndpoint = null, otelObserver.enable = false)";
            }
            {
              ok =
                evo.services.dns-blocker.otelEndpoint == "localhost:${toString ports.signoz-otlp-http}"
                && evo.services.dns-blocker.otelObserver.enable
                && (evo.systemd.services ? dnsblockd-otel-observer)
                && (evo.systemd.timers ? dnsblockd-otel-observer);
              msg = "evo-x2 must keep BOTH telemetry paths: its SigNoz collector is local and its node_exporter reads the textfile collector, so turning either off there darkens spans and blocklist freshness fleet-wide (the anti-phantom direction of the rpi3 leg)";
            }
          ];
          failed = builtins.filter (c: !c.ok) checks;
          failureLines = builtins.concatStringsSep "\n" (map (c: "echo ' - ${c.msg}'") failed);
        in
        if failed != [ ] then
          pkgs.runCommand "dnsblockd-block-listener" { } ''
            echo "dnsblockd block-listener contract failures:"
            ${failureLines}
            exit 1
          ''
        else
          pkgs.runCommand "dnsblockd-block-listener"
            {
              # The REAL rendered configs, realized through the ExecStart string
              # context: the shipped one and the null/off branch.
              exec = evo.systemd.services.dnsblockd.serviceConfig.ExecStart;
              execNoTelemetry = noTelemetry.systemd.services.dnsblockd.serviceConfig.ExecStart;
            }
            ''
              CFG="''${exec#* -c }"
              CFG_OFF="''${execNoTelemetry#* -c }"
              [ -f "$CFG" ] || { echo "rendered config not realized: $CFG"; exit 1; }
              [ -f "$CFG_OFF" ] || { echo "null-branch config not realized: $CFG_OFF"; exit 1; }
              ${pkgs.python3}/bin/python3 - "$CFG" "$CFG_OFF" <<'PYEOF'
              import json, sys

              cfg = json.load(open(sys.argv[1]))
              assert cfg["dns_block_response"] == "zero_ip", "dns_block_response must stay zero_ip on the host: it is the ADDRESS answer (the block IP), not 0.0.0.0"
              assert cfg["listen_addr"] == cfg["dns_block_ip"], "the block page must listen on the address blocked names resolve to, or that answer is unreachable"
              assert cfg["stats_addr"] == "127.0.0.1", "dashboard and admin API must stay on the loopback stats listener; the block ports serve the block page only"
              assert cfg["otlp_endpoint"] == "localhost:${toString ports.signoz-otlp-http}", "the DEFAULT must keep exporting: an omitted endpoint on a host with a local collector darkens spans"
              assert "blocklist_mapping_file" in cfg, "the mapping file is load-bearing: the runtime tree disagrees with it on 3596 of 2160110 domains (2026-12-07 probe), so it must never be dropped by a render change"
              off = json.load(open(sys.argv[2]))
              assert "otlp_endpoint" not in off, "otelEndpoint = null must OMIT the key, not render an empty one: the exporter would still start and retry"
              assert "blocklist_mapping_file" in off, "the null branch must change only the endpoint: everything else in the render stays put"
              print("dnsblockd block-listener: address answer, listener address, loopback stats listener, OTLP endpoint present/absent OK")
              PYEOF
              touch "$out"
            '';
    };
}
