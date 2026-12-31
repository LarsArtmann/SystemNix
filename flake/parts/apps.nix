# perSystem apps — operational CLI wrappers (deploy, pre/post-deploy checks,
# migrations, DMS helpers). mkApp wraps scripts/ via writeShellApplication.
# Split out of flake.nix 2026-10-08.
{
  inputs,
  root,
  theme,
  ...
}:
{
  perSystem =
    {
      pkgs,
      system,
      lib,
      ...
    }:
    {
      apps =
        let
          mkApp = name: description: runtimeInputs: scriptPath: {
            type = "app";
            program = "${
              pkgs.writeShellApplication {
                inherit name runtimeInputs;
                text = builtins.readFile scriptPath;
              }
            }/bin/${name}";
            meta.description = description;
          };
          rpi3BootstrapExpr = ''
            let
              flake = builtins.getFlake (toString ./.);
              lib = flake.inputs.nixpkgs.lib;
              host = flake.nixosConfigurations.rpi3-dns;
              firstBoot = host.extendModules {
                modules = [
                  {
                    services.dns-failover.enable = lib.mkForce false;
                    services.dns-blocker.enable = lib.mkForce false;
                    services.sops-config.enable = lib.mkForce false;
                  }
                ];
              };
            in
            firstBoot.config.system.build.sdImage
          '';
          mkSdImageApp = name: description: buildCommand: linkName: {
            type = "app";
            program = "${
              pkgs.writeShellApplication {
                inherit name;
                runtimeInputs = [
                  pkgs.coreutils
                  pkgs.git
                  pkgs.nix
                ];
                text = ''
                  cd "$(git rev-parse --show-toplevel)"
                  ${buildCommand}
                  echo "✓ image: $(readlink -f "${linkName}")"
                '';
              }
            }/bin/${name}";
            meta.description = description;
          };
        in
        {
          validate = mkApp "validate" "Validate flake without building" [ pkgs.nix ] (
            root + "/scripts/validate.sh"
          );
          fix-nixpkgs-lock =
            mkApp "fix-nixpkgs-lock"
              "Restore the flake.lock nixpkgs node to github type (one-command recovery from the tarball regression)"
              [ pkgs.nix pkgs.jq ]
              (root + "/scripts/fix-nixpkgs-lock.sh");
          migrate-hot-db =
            mkApp "migrate-hot-db"
              "User-run migration of a service dataDir onto the Samsung hot-DB tier (services.hot-db): prepare|finalize with pressure gate + verify"
              [
                pkgs.bash
                pkgs.coreutils
                pkgs.findutils
                pkgs.gawk
                pkgs.maintenance-entry-gate # freeze #19/#20/#21 entry gate
                pkgs.rsync
                pkgs.util-linux
              ]
              (root + "/scripts/migrate-hot-db.sh");
          migrate-buildcache =
            mkApp "migrate-buildcache"
              "One-time migration of build caches (Go/Rust/npm/pip/pnpm/playwright) to the USB SSD at /mnt/buildcache. Run BEFORE the first deploy of services.buildcache"
              [
                pkgs.coreutils # cut, du, find, tr, wc
                pkgs.e2fsprogs # e2label
                pkgs.findutils
                pkgs.gnugrep
                pkgs.maintenance-entry-gate # freeze #19/#20/#21 entry gate
                pkgs.rsync
                pkgs.trash-cli
                pkgs.util-linux # findmnt, mountpoint
              ]
              (root + "/scripts/migrate-buildcache.sh");
          pocket-id-login-code =
            mkApp "pocket-id-login-code" "Generate a one-time Pocket ID login code for a new device"
              [ pkgs.curl pkgs.jq ]
              (root + "/scripts/pocket-id-login-code.sh");
        }
        // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
          # evo-x2/NixOS operations apps. Linux-gated (2026-09-28): their
          # runtimeInputs carry Linux-only nixpkgs (systemd, procps,
          # efibootmgr, btrfs-progs, glibc) which REFUSE TO EVALUATE on
          # aarch64-darwin — plain `nix flake check` on a Linux runner
          # silently omits the darwin system, so the breakage is only
          # visible via `nix flake check --all-systems` (or on the Mac).
          deploy = mkApp "deploy" "Deploy NixOS config to evo-x2 via nh with post-deploy checks" [
            pkgs.nh
            pkgs.systemd
            pkgs.util-linux # flock — concurrent-deploy guard (T13)
            pkgs.procps # ps/pgrep — wedged switch_to-configuration detection
          ] (root + "/scripts/deploy.sh");
          rpi3-image =
            mkSdImageApp "rpi3-image"
              "Build the full rpi3-dns SD image into result-rpi3-dns (its VRRP secret decrypts only once the Pi's host key is a sops recipient; use rpi3-bootstrap-image for a first boot)"
              "nix build --out-link ${lib.escapeShellArg "result-rpi3-dns"} .#nixosConfigurations.rpi3-dns.config.system.build.sdImage"
              "result-rpi3-dns";
          rpi3-bootstrap-image =
            mkSdImageApp "rpi3-bootstrap-image"
              "Build the first-boot rpi3-dns SD image into result-rpi3-dns-bootstrap: the host config with DNS failover, the DNS blocker and sops off, so no secret is needed before the Pi's host key is registered"
              "nix build --impure --out-link ${lib.escapeShellArg "result-rpi3-dns-bootstrap"} --expr ${lib.escapeShellArg rpi3BootstrapExpr}"
              "result-rpi3-dns-bootstrap";
          rpi3-flash =
            mkApp "rpi3-flash"
              "Write an rpi3-dns SD image to the inserted SD card (plan only with --dry-run; SD cards only; mounted or swapped cards are refused; the written bytes are read back)"
              [
                pkgs.bash
                pkgs.coreutils
                pkgs.gnugrep
                pkgs.udev # udevadm
                pkgs.util-linux # lsblk, findmnt, blockdev
              ]
              (root + "/scripts/rpi3-flash.sh");
          kaby-iso =
            mkSdImageApp "kaby-iso"
              "Build the bootable kaby install image into result-kaby-iso (minimal server: SSH, optional Niri desktop, optional llama.cpp); the installed system is on the medium, so the installer runs nixos-install --system $(cat /etc/kaby-system) --no-root-password with no network and no key"
              "nix build --out-link ${lib.escapeShellArg "result-kaby-iso"} .#nixosConfigurations.kaby-iso.config.system.build.isoImage"
              "result-kaby-iso";
          deploy-rpi3 =
            mkApp "deploy-rpi3"
              "Deploy rpi3-dns to the Pi over SSH: build on this host, copy the closure, switch there, probe the result"
              [
                pkgs.coreutils
                pkgs.gnugrep
                pkgs.gnused
                pkgs.nix
                pkgs.nixos-rebuild
                pkgs.openssh
              ]
              (root + "/scripts/rpi3-deploy.sh");
          apfs-copy =
            mkApp "apfs-copy"
              "Copy a mounted FileVault APFS volume to the HDD pool as plain files and prove what landed (entry list, all-zero scan, optional checksum pass); started without root it elevates itself once"
              [
                pkgs.bash
                pkgs.coreutils
                pkgs.diffutils # cmp, diff
                pkgs.findutils
                pkgs.gnugrep
                pkgs.gnused
                pkgs.rsync
                pkgs.sudo # the self-elevation, where the NixOS wrapper is absent
                pkgs.util-linux # findmnt
              ]
              (root + "/scripts/extra1-apfs-copy.sh");
          phone-backup =
            mkApp "phone-backup"
              "Copy everything Android lets adb read from a phone to the HDD pool, then prove what landed against the phone's own listing (resumable, safe to interrupt, read-only on the phone)"
              [
                pkgs.android-tools # adb
                pkgs.bash
                pkgs.coreutils
                pkgs.findutils
                pkgs.gnugrep
                pkgs.gnused
              ]
              (root + "/scripts/phone-backup.sh");
          deploy-kaby =
            mkApp "deploy-kaby"
              "Deploy kaby over SSH: build on this host, copy the closure, switch there, probe the result (target root@kaby.lanAddress; says whether the provider keys are armed)"
              [
                pkgs.coreutils
                pkgs.gnugrep
                pkgs.jq
                pkgs.nix
                pkgs.nixos-rebuild
                pkgs.openssh
              ]
              (root + "/scripts/kaby-deploy.sh");
          deploy-broadwell =
            let
              inner = pkgs.writeShellApplication {
                name = "deploy-broadwell";
                runtimeInputs = [
                  pkgs.coreutils
                  pkgs.gnugrep
                  pkgs.jq
                  pkgs.nix
                  pkgs.nixos-rebuild
                  pkgs.openssh
                  pkgs.ssh-to-age # the recipient the machine's host key derives, before anything is copied
                ];
                text = builtins.readFile (root + "/scripts/broadwell-deploy.sh");
              };
              # The proof that runs inside the machine, so plain on purpose:
              # no PATH of this host, no errexit. Linted here like the wrapper.
              verify = pkgs.writeTextFile {
                name = "broadwell-verify.sh";
                executable = true;
                text = builtins.readFile (root + "/scripts/broadwell-verify.sh");
                checkPhase = ''
                  ${pkgs.lib.getExe pkgs.shellcheck} "$target"
                '';
              };
            in
            {
              type = "app";
              program = "${
                pkgs.runCommand "deploy-broadwell" { } ''
                  mkdir -p $out/bin
                  cp ${inner}/bin/deploy-broadwell $out/bin/deploy-broadwell
                  # Beside the binary, where it is beside the script in the
                  # repo: the script finds it relative to itself.
                  cp ${verify} $out/bin/broadwell-verify.sh
                ''
              }/bin/deploy-broadwell";
              meta.description = "Deploy broadwell (the Latitude E5450 laptop) over SSH: build on this host, copy the closure, switch there, probe the result; verify proves the installed machine with a verdict (target root@broadwell.lanAddress; says whether the ai-meter client key is armed and proves the machine's host key can decrypt it)";
            };
          check-on-broadwell =
            mkApp "check-on-broadwell"
              "Run one or more of this flake's checks (checks.x86_64-linux.<name>) on broadwell, the Latitude E5450 laptop: copies the flake and its inputs into the laptop's store, starts one transient unit per check there under a time and a memory bound, and reports each verdict (target root@broadwell.lanAddress; --detach leaves the units running)"
              [
                pkgs.coreutils
                pkgs.jq
                pkgs.nix
                pkgs.openssh
              ]
              (root + "/scripts/broadwell-check.sh");
          migrate-rust-cache =
            mkApp "migrate-rust-cache"
              "One-time setup of the dedicated Rust cache SSD (/mnt/rust-cache, second SanDisk SDSSDA240G): format btrfs, mount, and move rust/sccache/cargo off /mnt/buildcache. Run BEFORE the first deploy of services.rust-cache"
              [
                pkgs.btrfs-progs # mkfs.btrfs
                pkgs.coreutils # df, find, ls, rm, wc
                pkgs.findutils
                pkgs.maintenance-entry-gate # freeze #19/#20/#21 entry gate
                pkgs.rsync
                pkgs.util-linux # findmnt, mount, mountpoint, flock
              ]
              (root + "/scripts/migrate-rust-cache.sh");
          io-psi-forensics =
            mkApp "io-psi-forensics"
              "Snapshot per-cgroup I/O attribution + D-state stacks to /var/tmp (run during an I/O storm; same script the guard fires on trip)"
              [
                pkgs.coreutils
                pkgs.procps
                pkgs.gawk
                pkgs.gnugrep
                pkgs.findutils
                pkgs.systemd
              ]
              (root + "/scripts/io-psi-forensics.sh");
          guard-sim =
            mkApp "guard-sim"
              "Dry-run the REAL built memory-emergency-guard script against fixture cgroups and sleeper processes in a user namespace: [test|host|--live|--guard <binary>] [scenario...] (IO-PAUSE selection: scope bystanders, service listener, pause cap, vanishing /proc entries)"
              [
                pkgs.bash
                pkgs.coreutils
                pkgs.findutils
                pkgs.gawk
                pkgs.gnugrep
                pkgs.nix
                pkgs.procps
                pkgs.util-linux # mount, script, setsid, unshare
              ]
              (root + "/scripts/guard-sim.sh");
          pre-deploy-check =
            let
              # mkApp single-files scripts, but pre-deploy-check.sh
              # sources scripts/lib/metrics-gate.sh relative to its own
              # path — package the lib as a sibling so the wrapper's
              # runtime `source` resolves (2026-09-02: the refactor that
              # extracted the gate shipped without this and every deploy
              # aborted at the wrapper's runtime).
              inner = pkgs.writeShellApplication {
                name = "pre-deploy-check";
                runtimeInputs = [
                  pkgs.nix
                  pkgs.jq
                  pkgs.systemd
                  pkgs.sops
                  pkgs.ssh-to-age
                  # §9's port gate reads the live listeners with ss.
                  pkgs.iproute2
                ];
                text = builtins.readFile (root + "/scripts/pre-deploy-check.sh");
              };
            in
            {
              type = "app";
              program = "${
                pkgs.runCommand "pre-deploy-check" { } ''
                  mkdir -p $out/bin/lib
                  cp ${inner}/bin/pre-deploy-check $out/bin/pre-deploy-check
                  # Glob-stage EVERY scripts/lib helper: the script sources
                  # them relative to its own bin/lib dir, and the hand-listed
                  # form died at source time on five separate occasions when
                  # a new lib shipped without its staging line (metrics-gate
                  # 2026-09-02, vendor-freshness 2026-10-04, service-sanity
                  # 2026-10-10, storage-history 2026-10-12 x2). A superset
                  # costs bytes; a missing entry costs a dead deploy gate.
                  cp ${root}/scripts/lib/*.sh $out/bin/lib/
                  chmod +x $out/bin/pre-deploy-check
                ''
              }/bin/pre-deploy-check";
              meta.description = "Pre-deploy validation: catches boot-breaking issues before switch";
            };
          post-deploy-check =
            let
              # Same sibling-lib staging as pre-deploy-check: the script
              # sources scripts/lib/pressure-report.sh relative to its own
              # path, so package the lib next to the binary (2026-09-02
              # 21:57 deploy: the bare mkApp app failed its own build on
              # shellcheck SC1091/SC2016 and the smoke never ran).
              inner = pkgs.writeShellApplication {
                name = "post-deploy-check";
                runtimeInputs = [
                  pkgs.coreutils # date, wc, head, tr, sleep, id
                  pkgs.curl
                  pkgs.fish
                  pkgs.gawk # lib/pressure-report.sh PSI/zram arithmetic
                  pkgs.glibc # getent
                  pkgs.gnugrep
                  pkgs.jq
                  pkgs.nix
                  pkgs.procps # pgrep
                  pkgs.systemd # systemctl, journalctl
                ];
                text = builtins.readFile (root + "/scripts/post-deploy-check.sh");
              };
            in
            {
              type = "app";
              program = "${
                pkgs.runCommand "post-deploy-check" { } ''
                  mkdir -p $out/bin/lib
                  cp ${inner}/bin/post-deploy-check $out/bin/post-deploy-check
                  # Glob-stage EVERY scripts/lib helper (same rationale as
                  # pre-deploy-check above): the script sources libs relative
                  # to its own bin/lib dir, and every hand-listed entry here
                  # was once a deploy-gate death (pressure-report 2026-09-02,
                  # service-sanity 2026-10-10, storage-history 2026-10-12).
                  cp ${root}/scripts/lib/*.sh $out/bin/lib/
                  # The crush smoke section resolves helpers relative to
                  # BASH_SOURCE (the store bin dir), so stage the
                  # rc-test harness too or the check always fails with
                  # "No such file or directory" (2026-09-17 smoke).
                  cp ${root}/scripts/crush-rc-test.sh $out/bin/crush-rc-test.sh
                  chmod +x $out/bin/post-deploy-check
                ''
              }/bin/post-deploy-check";
              meta.description = "Post-deploy smoke test: verifies services are functional, not just alive";
            };
          pre-reboot-check =
            mkApp "pre-reboot-check"
              "Pre-reboot boot-chain audit: loader default -> ESP assets -> init on live store -> three-way profile anchor -> closure sanity -> initrd devices -> GC anchoring -> boot-mirror parity + armed path trigger (built after the 2026-09-07 stuck boot; hardened 2026-09-09)"
              [
                pkgs.btrfs-progs # filesystem show (MISSING device audit)
                pkgs.coreutils # stat, timeout, dirname, awk-free parsing helpers
                pkgs.diffutils # cmp (exit-4 predictor unit-file diffing) + boot-mirror tree diff
                pkgs.efibootmgr # §11: mirror EFI entry / BootOrder audit
                pkgs.gawk # loader.conf/entry parsing
                pkgs.gnugrep
                pkgs.nix # path-info closure sanity + nix-store gc-root queries
                pkgs.systemd # systemctl (quiet-window advisories, nix-gc timer, bootctl)
                pkgs.util-linux # findmnt + lsblk (mirror ESP device resolution)
              ]
              (root + "/scripts/pre-reboot-check.sh");
          boot-mirror-activate =
            mkApp "boot-mirror-activate"
              "Switch the firmware boot chain to the Samsung 2nd-boot-disk ESP: ensure its EFI entry exists and order it first (idempotent; QLC entries stay fallback)"
              [
                pkgs.coreutils # tr/cut/paste
                pkgs.efibootmgr
                pkgs.gnused
                pkgs.gawk
                pkgs.gnugrep
                pkgs.systemd # bootctl is-installed
                pkgs.util-linux # findmnt + lsblk
              ]
              (root + "/scripts/boot-mirror-activate.sh");
          btrfs-inventory = mkApp "btrfs-inventory" "List all BTRFS subvolumes, snapshots, and mount points" [
            pkgs.btrfs-progs
            pkgs.util-linux
            pkgs.coreutils
            pkgs.findutils
          ] (root + "/scripts/btrfs-subvolume-inventory.sh");
          verify-io-tiers = mkApp "verify-io-tiers" "Verify BFQ I/O priority tiers are correctly applied" [
            pkgs.systemd
            pkgs.procps
          ] (root + "/scripts/verify-io-tiers.sh");
          dns-diagnostics =
            mkApp "dns-diagnostics" "Run DNS stack diagnostics (resolution, blocking, stats, connectivity)"
              [
                pkgs.systemd
                pkgs.bind.dnsutils
                pkgs.curl
                pkgs.iproute2
                pkgs.iputils
                pkgs.jq
              ]
              (root + "/scripts/dns-diagnostics.sh");
          television = {
            type = "app";
            program = "${
              pkgs.callPackage (root + "/pkgs/television.nix") {
                src = root + "/pkgs/television";
                television = (import (root + "/platforms/common/dns-local.nix")).hostRecords.television;
                localNetworkModule = root + "/platforms/nixos/system/local-network.nix";
                hwidArmv7lStatic = inputs.hardware-identity.packages.${system}.hwid-armv7l-static or null;
                btopArmv7lStatic = inputs.self.packages.${system}.btop-armv7l-static or null;
              }
            }/bin/television-apply";
            meta.description = "Put SystemNix's files on the rooted television (boot hook, dnsblockd certificate, key, hwid CLI, btop), run the hook there and read everything back; --check compares only";
          };
          television-open = {
            type = "app";
            program = "${
              pkgs.callPackage (root + "/pkgs/television.nix") {
                src = root + "/pkgs/television";
                television = (import (root + "/platforms/common/dns-local.nix")).hostRecords.television;
                localNetworkModule = root + "/platforms/nixos/system/local-network.nix";
                hwidArmv7lStatic = inputs.hardware-identity.packages.${system}.hwid-armv7l-static or null;
                btopArmv7lStatic = inputs.self.packages.${system}.btop-armv7l-static or null;
              }
            }/bin/television-open";
            meta.description = "Wake the rooted television and open the dashboard in its second browser (the set proves its host key first); takes the screen of the set";
          };
          dms-restart = {
            type = "app";
            program = "${
              pkgs.writeShellApplication {
                name = "dms-restart";
                runtimeInputs = [ pkgs.systemd ];
                text = "systemctl --user restart dms.service && echo 'DMS restarted'";
              }
            }/bin/dms-restart";
            meta.description = "Restart DankMaterialShell desktop shell";
          };
          dms-locks = {
            type = "app";
            program = "${
              pkgs.callPackage (root + "/pkgs/dms-lock.nix") { inherit (theme) colors; }
            }/bin/dms-lock";
            meta.description = "Lock screen via DMS IPC (fallback: swaylock-effects with wallpaper + Catppuccin Mocha)";
          };
          dms-wallpaper-next = {
            type = "app";
            program = "${
              pkgs.writeShellApplication {
                name = "dms-wallpaper-next";
                runtimeInputs = [ inputs.dankMaterialShell.packages.${system}.default ];
                text = "dms ipc call wallpaper next";
              }
            }/bin/dms-wallpaper-next";
            meta.description = "Cycle to next wallpaper via DMS IPC";
          };
          crush-daily-backfill = {
            type = "app";
            program = "${
              pkgs.writeShellApplication {
                name = "crush-daily-backfill";
                runtimeInputs = [ inputs.crush-daily.packages.${system}.default ];
                text = ''exec crush-daily backfill "$@"'';
              }
            }/bin/crush-daily-backfill";
            meta.description = "Backfill crush-daily reports for zero-data or missing dates";
          };
          catalog-inventory =
            mkApp "catalog-inventory"
              "Export the full platform service inventory (services.catalog + services.integration across all hosts, per-service deployment locations, zero-deploy included) as JSON for catalog.home.lan"
              [ pkgs.nix pkgs.jq ]
              (root + "/scripts/catalog-inventory.sh");
          ai-stack-status =
            let
              # Ports from lib/ports.nix (berth-patterns plan T6: never
              # hardcoded) — injected as JSON env; the script stays
              # port-agnostic and the registry stays the single source.
              p = (import (root + "/lib/ports.nix")).ports;
              portsTable = builtins.toJSON [
                {
                  label = "flm public (socket)";
                  port = p.fastflowlm;
                  owner = "fastflowlm.socket";
                }
                {
                  label = "flm backend";
                  port = p.fastflowlm-backend;
                  owner = "fastflowlm.service";
                }
                {
                  label = "llama-chat";
                  port = p.llama-chat;
                  owner = "llama-chat.service";
                }
                {
                  label = "llama embeddings";
                  port = p.llama-embeddings;
                  owner = "llama-embeddings.service";
                }
                {
                  label = "llama reranker (reserved)";
                  port = p.llama-reranker;
                  owner = "llama-reranker.service";
                }
                {
                  label = "vlm e4b (socket)";
                  port = p.llama-vlm-e4b;
                  owner = "llama-vlm-e4b.socket";
                }
                {
                  label = "vlm e4b backend";
                  port = p.llama-vlm-e4b-backend;
                  owner = "llama-vlm-e4b.service";
                }
              ];
            in
            {
              type = "app";
              program = "${
                pkgs.writeShellApplication {
                  name = "ai-stack-status";
                  runtimeInputs = [
                    pkgs.coreutils
                    pkgs.gawk
                    pkgs.gnugrep
                    pkgs.gnused
                    pkgs.iproute2 # ss
                    pkgs.jq
                    pkgs.systemd # systemctl
                  ];
                  text = ''
                    export AI_STACK_PORTS='${portsTable}'
                    ${builtins.readFile (root + "/scripts/ai-stack-status.sh")}
                  '';
                }
              }/bin/ai-stack-status";
              meta.description = "AI-stack status in one command: unit states, port bind ownership (foreign-listener check), memory-guard freshness + leak gauges; exit 1 on red (--format json for agents)";
            };

          archive-qonto-corpus =
            mkApp "archive-qonto-corpus"
              "Reconcile the full Qonto corpus (statements, transaction attachments, fee invoices) into Paperless-ngx and wire document<->transaction links (idempotent, checksum-driven)"
              [
                pkgs.bash
                pkgs.coreutils
                pkgs.curl
                pkgs.findutils
                pkgs.gawk
                pkgs.gnugrep
                pkgs.gnused
                pkgs.jq
                pkgs.poppler-utils # renamed from poppler_utils in pinned nixpkgs f9a75f41 (eval fix, residue session 2026-11-11)
                pkgs.rsync
                pkgs.sqlite
              ]
              (root + "/scripts/archive-qonto-corpus.sh");

          archive-corpus-tree =
            mkApp "archive-corpus-tree"
              "Archive an exported folder tree into Paperless-ngx with deterministic metadata and a source_path field, and link its receipts to bank-sync transactions (checksum-driven, idempotent, dry-run first)"
              [
                pkgs.bash
                pkgs.coreutils
                pkgs.curl
                pkgs.findutils
                pkgs.gawk
                pkgs.gnugrep
                pkgs.gnused
                pkgs.jq
                pkgs.sqlite
              ]
              (root + "/scripts/archive-corpus-tree.sh");
        };
    };
}
