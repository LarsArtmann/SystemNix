{
  pkgs,
  inputs,
  system,
  ...
}:
let
  # Modern NixOS test runner — replaces the deprecated make-test-python.nix.
  # Same { nodes, testScript, name } shape, cleaner API.
  # stateVersion pin for synthetic VM nodes: unset nodes make nixpkgs warn
  # "defaulting to <release>" per node on every eval (the 01-52 warning
  # wall). The tester's own `defaults` key is merged into every node
  # (testing/nodes.nix) — cleaner than wrapping each node module (nodes
  # values are typed single-module; a list is rejected). mkDefault
  # silences the warnIf (it fires only at option-default priority 1500)
  # while every explicit per-test set (e.g. boot's 25.11) still wins; the
  # value equals the pin's own default (cfg.release), so eval behavior is
  # unchanged.
  makeTest =
    testSpec:
    pkgs.testers.runNixOSTest (
      testSpec
      // {
        defaults = {
          imports = pkgs.lib.toList (testSpec.defaults or [ ]) ++ [ stateVersionBase ];
        };
      }
    );
  stateVersionBase = {
    system.stateVersion = pkgs.lib.mkDefault "26.11";
  };
  # evo-x2's config supplies the REAL store scripts for the guard-artifact
  # test (artifact-level verification: test the shipped writeShellApplication
  # outputs, not reconstructions).
  self = inputs.self or (throw "tests/default.nix needs inputs.self");
in
{
  boot = makeTest {
    name = "boot";

    nodes.machine = _: {
      system.stateVersion = "25.11";
    };

    testScript = ''
      machine.start()
      machine.wait_for_unit("multi-user.target")
      machine.succeed("systemctl is-system-running | grep running")
    '';
  };

  searxng = makeTest (import ./test-searxng.nix { inherit pkgs; });

  hydra = makeTest (
    import ./test-hydra.nix {
      inherit pkgs;
      inherit (pkgs) lib;
    }
  );
  caddy-auth-patterns = makeTest (import ./test-caddy-auth.nix { inherit pkgs; });
  caddy-mint = makeTest (import ./test-caddy-mint.nix { inherit pkgs inputs; });
  gatus-patterns = makeTest (import ./test-gatus-patterns.nix { inherit pkgs; });
  pma-identity = makeTest (import ./test-pma-identity.nix { inherit pkgs; });
  ksm = makeTest (import ./test-ksm.nix { inherit pkgs; });
  port-uniqueness = makeTest (import ./test-port-uniqueness.nix { inherit pkgs; });
  browser-history = makeTest (import ./test-browser-history.nix { inherit pkgs inputs; });
  paperless = makeTest (import ./test-paperless.nix { inherit inputs; });
  paperless-gpt = makeTest (import ./test-paperless-gpt.nix { inherit inputs; });
  paperless-triage = makeTest (import ./test-paperless-triage.nix { inherit pkgs; });
  drive-paperless-e2e = makeTest (import ./test-drive-paperless-e2e.nix { inherit inputs; });
  hermes = makeTest (import ./test-hermes.nix { inherit pkgs inputs; });
  cv = makeTest (import ./test-cv.nix { inherit pkgs inputs; });
  memory-emergency-guard = makeTest (import ./test-memory-emergency-guard.nix { inherit pkgs; });
  # test-scrub-guard.nix already returns a runNixOSTest result (it needs
  # `self` to sed-stub the REAL evo-x2 guard artifact), so wrapping it in
  # makeTest applied runNixOSTest to an already-built test → flake check
  # died with "unsupported attribute `containers`" and NO .nix commit on
  # this tree could pass the pre-commit gate (fixed 2026-10-28).
  scrub-guard = import ./test-scrub-guard.nix {
    inherit pkgs;
    inherit (inputs) self;
  };
  sev1-escalation = makeTest (import ./test-sev1-escalation.nix { inherit pkgs; });
  pool-recovery = makeTest (import ./test-pool-recovery.nix { inherit pkgs; });
  buildcache-recovery = makeTest (import ./test-buildcache-recovery.nix { inherit pkgs; });
  upholds-convergence = makeTest (import ./test-upholds-convergence.nix { inherit pkgs; });
  hot-user-caches = makeTest (import ./test-hot-user-caches.nix { inherit pkgs; });
  btrbk-rescue = makeTest (import ./test-btrbk-rescue.nix { inherit pkgs; });
  disko-layout = makeTest (import ./test-disko-layout.nix { inherit pkgs inputs; });
  session-boot-audit = import ./test-session-boot-audit.nix { inherit pkgs inputs system; };
  niri-session-config = import ./test-niri-session-config.nix { inherit pkgs; };
  niri-session = makeTest (import ./test-niri-session.nix { inherit pkgs; });
  tmp-cleanup = makeTest (import ./test-tmp-cleanup.nix { inherit pkgs inputs; });
  tmp-cleaner-audit = import ./test-tmp-cleaner-audit.nix { inherit pkgs inputs system; };
  service-health-check = import ./test-service-health-check.nix { inherit pkgs inputs system; };
  sops-key-audit = import ./test-sops-key-audit.nix { inherit pkgs inputs system; };
  sops-recipient-audit = import ./test-sops-recipient-audit.nix { inherit pkgs inputs system; };
  integration-registry = import ./test-integration.nix { inherit pkgs inputs system; };
  discordsync-immich-shape = import ./test-discordsync-immich-shape.nix {
    inherit pkgs inputs system;
  };
  cloud-domain = import ./test-cloud-domain.nix { inherit pkgs inputs system; };
  dns-blocker-render = import ./test-dns-blocker-render.nix { inherit pkgs inputs system; };
  notify-p0-render = import ./test-notify-p0.nix { inherit pkgs inputs; };
  notify-failure-cause-vm = makeTest (
    import ./test-notify-failure-cause-vm.nix { inherit pkgs inputs; }
  );
  catalog = import ./test-catalog.nix { inherit pkgs inputs system; };
  systemd-shape-audit = import ./test-systemd-shape-audit.nix { inherit pkgs inputs system; };
  stray-unit-audit = import ./test-stray-unit-audit.nix { inherit pkgs inputs system; };
  port-registry-audit = import ./test-port-registry-audit.nix { inherit pkgs inputs system; };
  harden-lifecycle = import ./test-harden-lifecycle.nix { inherit pkgs inputs; };
  geometrikks-caps = import ./test-geometrikks-caps.nix { inherit pkgs inputs; };
  crowdsec-render = import ./test-crowdsec-render.nix { inherit pkgs inputs; };
  mkfilesystem =
    let
      outcome = import ./test-mkFilesystem.nix { inherit (pkgs) lib; };
    in
    pkgs.runCommand "test-mkFilesystem" { } "echo ${outcome} > $out";
  # evo-x2 must run the Go modloc from the modloc flake input, not the
  # legacy bash module from nixos-modules (whose store name carries no
  # "modloc-" prefix). Eval-only: pure package-path equality. Negative leg:
  # the SAME equality/name predicate must REJECT the legacy bash module's
  # package — evaluated here via evalModules with programs.modloc.enable
  # (the module also writes environment.systemPackages, a NixOS option bare
  # evalModules lacks, so that option is stubbed in; pure path-name eval,
  # nothing is built).
  modloc-package =
    let
      configured = inputs.self.nixosConfigurations.evo-x2.config.programs.modloc.package;
      expected = inputs.modloc.packages.${system}.default;
      legacyBashPackage =
        (pkgs.lib.modules.evalModules {
          modules = [
            inputs.nixos-modules.nixosModules.modloc
            {
              options.environment.systemPackages = pkgs.lib.mkOption {
                type = pkgs.lib.types.listOf pkgs.lib.types.package;
                default = [ ];
              };
              config.programs.modloc.enable = true;
            }
          ];
          specialArgs = { inherit pkgs; };
        }).config.programs.modloc.package;
    in
    pkgs.runCommand "modloc-package-check" { } ''
      want=${expected}
      got=${configured}
      if [ "$got" != "$want" ]; then
        echo "modloc-package: evo-x2 programs.modloc.package is $got, expected the modloc flake package $want"
        exit 1
      fi
      legacy=${legacyBashPackage}
      if [ "$legacy" = "$want" ]; then
        echo "modloc-package: legacy bash module package $legacy satisfies the equality check — the negative proof no longer holds"
        exit 1
      fi
      legacyName=''${legacy##*-}
      case $legacyName in
        modloc-*)
          echo "modloc-package: legacy bash module store name $legacyName looks versioned like the Go flake package — the name discriminator no longer holds"
          exit 1
          ;;
      esac
      touch "$out"
    '';
  mount-gating-audit = import ./test-mount-gating-audit.nix { inherit pkgs inputs system; };
  gatus-coverage-audit = import ./test-gatus-coverage-audit.nix { inherit pkgs inputs system; };
  deploy-restart-audit = import ./test-deploy-restart-audit.nix { inherit pkgs inputs system; };
  tq-agent-pool = import ./test-tq-agent-pool.nix { inherit pkgs inputs system; };
  inboxclean-paperless = import ./test-inboxclean-paperless.nix { inherit pkgs inputs system; };
  bank-sync-paperless = import ./test-bank-sync-paperless.nix { inherit pkgs inputs system; };
  llama-chat-accelerator = import ./test-llama-chat-accelerator.nix { inherit pkgs inputs system; };
  llama-vlm-accelerator = import ./test-llama-vlm-accelerator.nix { inherit pkgs inputs system; };
  # The projector of a llama.cpp model, both store scripts on real fixtures.
  llama-mmproj = import ./test-llama-mmproj.nix { inherit pkgs inputs system; };
  mail-relay = makeTest (import ./test-mail-relay.nix { inherit pkgs; });
  wifi-failover = makeTest (import ./test-wifi-failover.nix { inherit inputs; });
  # Pure-eval pin for the delegation layer (gateway feed, reachability
  # trigger, 5 GiB cadence, desktop hook argv) on both sides of the lock float.
  wifi-failover-delegation = import ./test-wifi-failover-delegation.nix { inherit pkgs inputs; };
  miniflux = makeTest (import ./test-miniflux.nix { inherit pkgs; });
  architecture-catalog = makeTest (import ./test-architecture-catalog.nix { inherit pkgs; });
  hot-db = makeTest (import ./test-hot-db.nix { inherit pkgs; });
  hot-db-assertions = import ./test-hot-db-assertions.nix { inherit pkgs inputs system; };
  # journal-hot + caddy-logs-hot VM tests RETIRED (2026-11-12, W3b): the
  # boot-behavior coverage moved to the collection (checks hot-tier-journal-vm
  # + hot-tier-caddy-vm drive the delegated services.hot-tier options); the
  # delegation layers themselves are pinned by rendered-unit parity + the
  # host-eval selftests.
  root-prune-guard = makeTest (import ./test-root-prune-guard.nix { inherit pkgs; });
  crush-hot-db = makeTest (import ./test-crush-hot-db.nix { inherit pkgs inputs; });
  crush-daily = makeTest (import ./test-crush-daily.nix { inherit pkgs inputs; });
  crush-config = import ./test-crush-config.nix { inherit pkgs inputs; };
  ai-meter-vm = makeTest (import ./test-ai-meter.nix { inherit pkgs inputs; });
  restic-app-dumps = makeTest (import ./test-restic-app-dumps.nix { inherit pkgs; });
  nix-email-contract = import ./test-nix-email.nix { inherit pkgs inputs system; };
  nsfw-classifier = import ./test-nsfw-classifier.nix { inherit pkgs inputs system; };
  fastflowlm-idle-check = import ./test-fastflowlm-idle.nix { inherit pkgs self; };
  kdump-capture-boot = makeTest (import ./test-kdump-capture-boot.nix { inherit pkgs; });
  port-guard-check = import ./test-port-guard.nix { inherit pkgs self; };
  infra-health = import ./test-infra-health.nix { inherit pkgs inputs system; };
  television-dashboard = import ./test-television-dashboard.nix { inherit pkgs inputs system; };
  television-hook = import ./test-television-hook.nix { inherit pkgs inputs system; };
  television-hook-vm = makeTest (import ./test-television-hook-vm.nix { inherit pkgs inputs; });
  infra-health-vm = makeTest (import ./test-infra-health-vm.nix { inherit pkgs inputs; });
  knowledge-graph = import ./test-knowledge-graph.nix { inherit pkgs inputs system; };
  overview = import ./test-overview.nix { inherit pkgs inputs system; };
  touchbase = import ./test-touchbase.nix { inherit pkgs inputs system; };
  grimmory = import ./test-grimmory.nix { inherit pkgs inputs system; };
  storbi = import ./test-storbi.nix { inherit pkgs inputs system; };
  business-networking = import ./test-business-networking.nix { inherit pkgs inputs system; };
  # The two services under their real units: the daemon's dry run, its
  # arming gate, its nightly copy; the dashboard's real start out of the
  # checkout and its restart on a changed CSV.
  touchbase-vm = makeTest (import ./test-touchbase-vm.nix { inherit pkgs inputs; });
  business-networking-vm = makeTest (
    import ./test-business-networking-vm.nix { inherit pkgs inputs; }
  );
  stargazer-log = import ./test-stargazer-log.nix { inherit pkgs inputs system; };
  # The stars log under its real unit: the notify start, the credential
  # path, a placeholder that exports nothing and a token that does.
  stargazer-log-vm = makeTest (import ./test-stargazer-log-vm.nix { inherit pkgs inputs; });
  # Realises stargazer-log through the locked input's own pins (its
  # go-modules vendorHash and toolchain), so a lock float that re-stales the
  # vendorHash fails `nix flake check` here instead of the deploy. It runs
  # the binary once.
  stargazer-log-bin = pkgs.runCommand "stargazer-log-bin-check" { } ''
    ${
      inputs.stargazer-log.packages.${system}.default
    }/bin/stargazer-log version | grep -x 'stargazer-log .*'
    touch "$out"
  '';
  # gmbhg (the HGB annual-statements engine): the resolved config of a
  # minimal host, the module's own assertions tripped once each.
  gmbhg = import ./test-gmbhg.nix { inherit pkgs inputs system; };
  # The engine under its real unit, behind the real sops activation: the key
  # that reaches the process, loopback only, the open door, the copy of a
  # running store, a clean stop, a start that never answers ending failed.
  gmbhg-vm = makeTest (import ./test-gmbhg-vm.nix { inherit pkgs inputs; });
  # Realises the engine through the locked input's own pins, so a lock float
  # that re-stales a vendorHash fails `nix flake check` here instead of the
  # deploy. It runs the binary once.
  gmbhg-bin = pkgs.runCommand "gmbhg-bin-check" { } ''
    ${inputs.GmbH.packages.${system}.default}/bin/hgb-engine version | grep -x 'hgb-engine .*'
    touch "$out"
  '';
  # contract-automation (GBCA): the resolved config of a minimal host, the
  # module's own assertions tripped once each, the two gatus legs.
  contract-automation = import ./test-contract-automation.nix { inherit pkgs inputs system; };
  # The server under its real unit, behind a firewall that trusts the LAN as
  # evo-x2 does: the port refused from a second machine, the page, the
  # documents, an invalid input's answer.
  contract-automation-vm = makeTest (
    import ./test-contract-automation-vm.nix { inherit pkgs inputs; }
  );
  # Realises the server through the locked input's own pins and runs the
  # binary once.
  contract-automation-bin = pkgs.runCommand "contract-automation-bin-check" { } ''
    ${
      inputs.german-business-contract-automation.packages.${system}.default
    }/bin/business-contract-automation version | grep -x 'business-contract-automation version .*'
    touch "$out"
  '';
  # legal-graph: the resolved config of a minimal host, the module's own
  # assertions tripped once each, the three gatus legs.
  legal-graph = import ./test-legal-graph.nix { inherit pkgs inputs system; };
  # Realises the server through the locked input's own pins (its go-modules
  # vendorHash and toolchain) and runs the binary once: it has no -version,
  # its usage names -config (Go's flag package ends -h with 0).
  legal-graph-bin = pkgs.runCommand "legal-graph-bin-check" { } ''
    usage=$(${inputs.legal-graph-ai-system.packages.${system}.default}/bin/server -h 2>&1)
    echo "$usage" | grep -q -- '-config'
    touch "$out"
  '';
  # The server under its real unit in a VM: a corpus on the host's disk,
  # bound read-only; ready after the prewarm; a search with hits; loopback
  # only; a corpus change with a restart; a corpus it cannot read, refused
  # before the server starts.
  legal-graph-vm = makeTest (import ./test-legal-graph-vm.nix { inherit pkgs inputs; });

  # ksef-sandbox: the resolved shape of a minimal host, the registry fan-out
  # as a monitored-only tile, the two body patterns of its checks through the
  # pinned gatus's own matcher, beside the YAML layer, and the module's own
  # assertions tripped once each.
  ksef-sandbox = import ./test-ksef-sandbox.nix { inherit pkgs inputs system; };

  # Its binary through the lock: the version line names its revision, serve
  # names the three flags the unit passes — and no host flag. The day one
  # appears this leg fails on purpose: bind loopback then, and the filter
  # stops being the only thing between the LAN and the listener.
  ksef-sandbox-bin = pkgs.runCommand "ksef-sandbox-bin-check" { } ''
    ksef() { "${inputs.ksef-sandbox.packages.${system}.default}/bin/ksef" "$@"; }
    version=$(ksef version 2>&1)
    echo "$version" | grep -q '^ksef v[0-9a-f]\{7,\}' || { echo "version line: $version" >&2; exit 1; }
    # --help exits 2 (Go's flag package): under the builder's errexit the
    # assignment would end the script without a word.
    usage=$(ksef serve --help 2>&1 || true)
    echo "$usage" | grep -q -- '-mode string'
    echo "$usage" | grep -q -- '-port string'
    echo "$usage" | grep -q -- '-store string'
    if echo "$usage" | grep -q -- '-host'; then
      echo "ksef serve has a host flag now: bind 127.0.0.1 in modules/nixos/services/ksef-sandbox.nix and revisit its filter paragraph" >&2
      exit 1
    fi
    touch "$out"
  '';

  # The emulator under its real unit in a VM: ready answered under its own
  # user with its state directory; a challenge; the wildcard listener
  # unreachable from the wire while a twin on the same wire answers; the
  # store written after a first session; a start that never answers.
  ksef-sandbox-vm = makeTest (import ./test-ksef-sandbox-vm.nix { inherit pkgs inputs; });
  # Realises dotgen through the locked input's own pins (its go-modules
  # vendorHash and toolchain), so a lock float that re-stales the vendorHash
  # fails `nix flake check` here instead of the deploy. It runs the binary
  # once and requires the three CLIs lib/lars-packages.nix puts on PATH.
  knowledge-graph-dotgen = pkgs.runCommand "knowledge-graph-dotgen-check" { } ''
    onPath=${inputs.knowledge-graph.packages.${system}.default}
    for bin in dotgen linklint commandlint; do
      test -x "$onPath/bin/$bin" || {
        echo "knowledge-graph-dotgen: $onPath/bin/$bin is missing"
        exit 1
      }
    done
    "${inputs.knowledge-graph.packages.${system}.dotgen}/bin/dotgen" -h
    touch "$out"
  '';
  knowledge-graph-vm = makeTest (import ./test-knowledge-graph-vm.nix { inherit pkgs inputs; });
  dns-failover = makeTest (import ./test-dns-failover.nix { inherit pkgs inputs; });
  time-server = makeTest (import ./test-time-server.nix { inherit pkgs inputs; });
  time-server-config = import ./test-time-server-config.nix { inherit pkgs inputs system; };
  # The `hwid` CLI on every system's PATH (owner, 2026-12-19), read back from
  # the evaluated hosts, and the binary run once in the sandbox.
  hardware-identity-config = import ./test-hardware-identity-config.nix {
    inherit pkgs inputs system;
  };
  kaby-config = import ./test-kaby-config.nix { inherit pkgs inputs system; };
  # The initrd of the installed kaby carries every module its disk geometry
  # names. A name that is missing from that list, spelled another way, or
  # renamed by a kernel drops out of the archive without a word, and the disk
  # then boots from fewer places: the first disk of 2026-12-16 lacked `uas`
  # that way, found four hours after it had left for the machine. This unpacks
  # the real archive and reads the names of its module files.
  kaby-initrd-modules =
    let
      declared = (import ../platforms/nixos/kaby/hardware.nix).boot.initrd.availableKernelModules;
      declaredList = pkgs.writeText "kaby-initrd-declared-modules" (
        pkgs.lib.concatStringsSep "\n" declared
      );
    in
    pkgs.runCommand "kaby-initrd-modules"
      {
        nativeBuildInputs = [
          pkgs.zstd
          pkgs.xz
          pkgs.cpio
        ];
      }
      ''
          initrd=${inputs.self.nixosConfigurations.kaby.config.system.build.initialRamdisk}/initrd
          # A NixOS initrd is a plain cpio archive (the early microcode) followed
          # by the main archive, zstd or xz compressed. The frame is found by its
          # magic, read as bytes (C locale); a file without one is read as plain
          # cpio.
          export LC_ALL=C
          zoff=$({ grep -a -b -o -m 1 -P '\x28\xB5\x2F\xFD' "$initrd" || true; } | head -n 1 | cut -d: -f1)
          xoff=$({ grep -a -b -o -m 1 -P '\xFD7zXZ\x00' "$initrd" || true; } | head -n 1 | cut -d: -f1)
          if [ -n "$zoff" ] && { [ -z "$xoff" ] || [ "$zoff" -lt "$xoff" ]; }; then
            tail -c +"$((zoff + 1))" "$initrd" | zstd -dc > main.cpio
          elif [ -n "$xoff" ]; then
            tail -c +"$((xoff + 1))" "$initrd" | xz -dc > main.cpio
          else
            cp "$initrd" main.cpio
          fi
          # Module files only, by base name without ".ko" and its compression
        # suffix. The delimiter is "#": with "|" it would turn the alternation
        # "\|" into a literal pipe (four builds of this line, 2026-12-16).
        cpio -it --quiet < main.cpio | sed -n -e '/\.ko\(\.zst\|\.xz\)\{0,1\}$/ { s#.*/##; s#\.ko.*$##; p; }' | tr '-' '_' > modules
          count=$(wc -l < modules)
          [ "$count" -gt 0 ] || { echo "kaby-initrd-modules: no module file found in $initrd"; exit 1; }
          missing=0
          while read -r name; do
            want=''${name//-/_}
            if ! grep -q -x -F "$want" modules; then
              echo "kaby-initrd-modules: $name is declared in platforms/nixos/kaby/hardware.nix and is not in kaby's initrd"
              missing=1
            fi
          done < ${declaredList}
          [ "$missing" = 0 ]
          echo "kaby-initrd-modules: $count module files in the initrd, every declared name present" > $out
      '';
  kaby-network = makeTest (import ./test-kaby-network.nix { inherit pkgs inputs; });
  kaby-fallback-boot = makeTest (import ./test-kaby-fallback-boot.nix { inherit pkgs inputs; });
  broadwell-config = import ./test-broadwell-config.nix { inherit pkgs inputs system; };
  broadwell-boot = makeTest (import ./test-broadwell-boot.nix { inherit pkgs inputs; });
  broadwell-runner = makeTest (import ./test-broadwell-runner.nix { inherit pkgs inputs; });
  broadwell-netbird = makeTest (import ./test-broadwell-netbird.nix { inherit pkgs inputs; });
  broadwell-deploy = import ./test-broadwell-deploy.nix { inherit pkgs self; };
  broadwell-check = import ./test-broadwell-check.nix { inherit pkgs self; };
  broadwell-watchdog = import ./test-broadwell-watchdog.nix { inherit pkgs inputs; };
  rpi3-deploy = import ./test-rpi3-deploy.nix { inherit pkgs self; };
  bench-redact = import ./test-bench-redact.nix { inherit pkgs; };
  bench-run-memory = import ./test-bench-run-memory.nix { inherit pkgs; };
  bench-watchdog = import ./test-bench-watchdog.nix { inherit pkgs; };
}
// (import ./test-scripts.nix { inherit pkgs self; })
