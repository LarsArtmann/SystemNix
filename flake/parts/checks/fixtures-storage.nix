# Behavioral fixtures for storage scripts: borg-restore-drill, root-prune
# guard, btrfs scrub staleness. Split out of flake.nix 2026-10-08.
{ inputs, root, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      ...
    }:
    {
      checks = {
        # Behavioral fixture for scripts/borg-restore-drill.sh
        # (2026-09-24 storage TODO; docs/status report §f.6). The
        # drill is a PLAIN bash script (no writeShellApplication
        # wrapper), so direct PATH stubs work — but it resolves borg
        # via `nix build --print-out-paths --impure --expr`, so the
        # `nix` binary must be stubbed TOO (it prints the stub tree
        # carrying bin/borg). Covers: root-gate die, bogus `--local`
        # die, repo-without-config die, PLACEHOLDER-repo tripwire
        # (fixture BORG_ENV_FILE + id-stub root) + its secrets-missing
        # sibling, happy-path PASS (--local with stubbed borg), and
        # the --verify-data deep-integrity branch (1.x --help probe →
        # --dry-run fallback). Plus a MUTATION NEGATIVE (2026-09-25):
        # a drill COPY with the root gate neutered must FAIL the
        # root-gate case's assertion — proves the fixture exercises
        # the real script content rather than passing vacuously
        # (behavioral twin of scripts/negative-test-lints.sh;
        # anchor-drift-guarded so a no-op sed fails loudly). NOT
        # reachable in the sandbox: the
        # real-mode /mnt/hot mountpoint gate sits BEHIND the
        # `/run/secrets/*` existence checks and `[ -e ]` is a bash
        # builtin that cannot be stubbed — the secrets-missing die is
        # its direct predecessor and is asserted instead.
        #
        # Env-path-pin negative case (folded 2026-09-25 per
        # TODO_LIST/storage.md): the eval-time assertion in
        # platforms/nixos/system/backup.nix pins the drill's
        # BORG_ENV_FILE default to the rendered borg-env sops template;
        # the 2026-09-23 drift probe was hand-run once and ephemeral, so
        # the folded asserts below are its standing regression
        # (test-sops-key-audit shape — pass/fail chosen at eval, fires on
        # every flake check incl. --no-build): control (real module
        # passes), script drift (a sed-drifted COPY of the drill fed to a
        # single-anchor copy of backup.nix — the module's lib import
        # stays lazy while dormant, so the toFile'd copy only needs the
        # script line rewritten), and template-path override (a forced
        # sops.templates."borg-env".path must fire the pin too). Both
        # drift directions run in a MINIMAL nixosSystem co-importing the
        # integration module: backup.nix defines services.integration
        # unconditionally and the empty definition at the undeclared path
        # errors otherwise; evo-x2's full assertions list is NOT forced
        # here — on the enabled shape it realizes the monitor365
        # prepared-source context, which cannot build (private crate).
        borg-restore-drill-fixture =
          let
            pinMessage = "borg-restore-drill env-path pin";
            failingPin =
              assertions: builtins.filter (a: !a.assertion && lib.hasInfix pinMessage a.message) assertions;
            # The fixture's NixOS eval is platform-INDEPENDENT (backup.nix
            # + integration + sops modules carry no host arch), but it
            # must NOT inherit the CHECKING system: on aarch64-darwin
            # `nixosSystem { system = "aarch64-darwin"; }` dies — which
            # plain `nix flake check` on a Linux runner never sees (it
            # silently omits incompatible systems). Pin to linux so the
            # negative cases stay LIVE on every platform (eval-only,
            # same shape as the evo-x2 cross-system evals in
            # disko-samsung-tlc / offsite-borg-positive-render).
            pinAssertionsOf =
              modules:
              (inputs.nixpkgs.lib.nixosSystem {
                system = "x86_64-linux";
                modules = modules ++ [ { system.stateVersion = "26.11"; } ];
              }).config.assertions;

            # The drifted module injects the drift through the
            # drillScript option (inline string) — NOT through
            # builtins.toFile + import: a toFile source path is
            # un-rooted, so a GC sweep (or the flake eval cache
            # serving the stale path) breaks every eval-only gate
            # with "path '…-backup-drifted.nix' is not valid".
            driftedModule = {
              services.offsite-borg.drillScript =
                lib.replaceStrings [ "/run/secrets/rendered/borg-env" ] [ "/run/secrets/rendered/borg-env-DRIFT" ]
                  (builtins.readFile (root + "/scripts/borg-restore-drill.sh"));
            };

            # enable=true + declared template so the guard consults the
            # template's .path (while dormant it pins the sops-nix
            # default shape, making a path override inert).
            templateOverrideModules = [
              inputs.self.nixosModules.integration
              inputs.sops-nix.nixosModules.sops
              (root + "/platforms/nixos/system/backup.nix")
              {
                services.offsite-borg.enable = true;
                sops.templates."borg-env".content = "BORG_REPO=x";
                sops.templates."borg-env".path = lib.mkOverride 50 "/run/secrets/rendered/borg-env-DRIFT";
                sops.templates."borg-ssh-key".content = "x\n";
                sops.templates."borg-ssh-key".path = "/run/secrets/borg_ssh_key";
              }
            ];

            controlFailing = failingPin (pinAssertionsOf [
              inputs.self.nixosModules.integration
              (root + "/platforms/nixos/system/backup.nix")
            ]);
            scriptDriftFailing = failingPin (pinAssertionsOf [
              inputs.self.nixosModules.integration
              (root + "/platforms/nixos/system/backup.nix")
              driftedModule
            ]);
            templateDriftFailing = failingPin (pinAssertionsOf templateOverrideModules);

            pinGuards =
              assert controlFailing == [ ];
              assert scriptDriftFailing != [ ];
              assert lib.hasInfix ''BORG_ENV_FILE="''${BORG_ENV_FILE:-/run/secrets/rendered/borg-env}"''
                (builtins.head scriptDriftFailing).message;
              assert templateDriftFailing != [ ];
              assert lib.hasInfix "borg-env-DRIFT" (builtins.head templateDriftFailing).message;
              true;
          in
          builtins.deepSeq pinGuards (
            pkgs.runCommand "borg-restore-drill-fixture"
              {
                nativeBuildInputs = with pkgs; [
                  bash
                  coreutils
                  gnugrep
                  gnused
                ];
              }
              ''
                set -euo pipefail
                FIX=$(mktemp -d)
                BIN="$FIX/bin"; mkdir -p "$BIN"
                ROOT="$FIX/root"; ROOTBIN="$ROOT/bin"; mkdir -p "$ROOTBIN"
                export XDG_STATE_HOME="$FIX/state"; mkdir -p "$XDG_STATE_HOME"
                export STUB_NIX_OUT="$ROOT"

                # ---- nix stub: the drill resolves borg through
                # `nix build --no-link --print-out-paths --impure`; the
                # stub prints the stub tree (bin/borg lives there).
                cat > "$BIN/nix" <<'STUBEOF'
                #!${pkgs.bash}/bin/bash
                echo "''${STUB_NIX_OUT:?STUB_NIX_OUT unset}"
                STUBEOF

                # ---- id stub: real mode's `[ "$(id -u)" -eq 0 ]` gate.
                # STUB_ROOT=1 fakes root for the env-file die cases;
                # unset → uid 1000 → the root-gate die (same observable
                # outcome as the sandbox's real non-root builder).
                cat > "$BIN/id" <<'STUBEOF'
                #!${pkgs.bash}/bin/bash
                if [ "''${1:-}" = "-u" ]; then
                  if [ -n "''${STUB_ROOT:-}" ]; then echo 0; else echo 1000; fi
                  exit 0
                fi
                echo "uid=1000(fixture)"; exit 0
                STUBEOF

                # ---- borg stub: version/list/extract covering the
                # drill's exact call shapes. extract writes the subset
                # files into its CWD (the drill's scratch dir). Unknown
                # FLAGS are dropped (dash-prefixed → shift), never
                # collected as paths — the drill's `borg extract --help`
                # borg2-capability probe once became a junk `--help` file
                # in the invoking cwd, got daemon-committed twice, and
                # broke the push-protection hook repo-wide (2026-09-25).
                cat > "$ROOTBIN/borg" <<'STUBEOF'
                #!${pkgs.bash}/bin/bash
                cmd="''${1:-}"
                case "$cmd" in
                  --version) echo "borg 1.4.5-fixture-stub"; exit 0 ;;
                  list)
                    if [ "''${2:-}" = "--last" ]; then
                      echo "fixture-archive-$(date -u +%Y%m%d%H%M%S)  $(date -u +%Y-%m-%dT%H:%M:%S)  0000000000000000000000000000000000000000000000000000000000000000"
                    else
                      echo "fixture-archive-pinned  $(date -u +%Y-%m-%dT%H:%M:%S)  0000000000000000000000000000000000000000000000000000000000000000"
                    fi
                    exit 0 ;;
                  extract)
                    shift
                    dry=0; paths=()
                    while [ $# -gt 0 ]; do
                      case "$1" in
                        --list) shift ;;
                        --dry-run|--verify-data) [ "$1" = "--dry-run" ] && dry=1; shift ;;
                        ::*) shift ;;
                        # Drop unknown flags (borg2-capability probe);
                        # only non-dash tokens collect as subset paths.
                        -*) shift ;;
                        *) paths+=("''$1"); shift ;;
                      esac
                    done
                    [ "$dry" = 1 ] && exit 0
                    for p in "''${paths[@]}"; do
                      mkdir -p "$(dirname "$p")"
                      printf 'borg-restore-drill-fixture: %s\n' "$p" > "$p"
                    done
                    exit 0 ;;
                  *) echo "borg stub: unhandled subcommand: $cmd" >&2; exit 2 ;;
                esac
                STUBEOF
                chmod +x "$BIN/nix" "$BIN/id" "$ROOTBIN/borg"
                export PATH="$ROOT/bin:$BIN:$PATH"

                DRILL="$FIX/borg-restore-drill.sh"
                cp ${root}/scripts/borg-restore-drill.sh "$DRILL"
                chmod +x "$DRILL"

                rc=0; capt=""
                run() { capt=$(bash "$DRILL" "''$@" 2>&1) && rc=0 || rc=$?; }
                need_rc() { [ "$rc" = "$2" ] || { echo "FAIL $1: rc=$rc want $2"; printf '%s\n' "$capt"; exit 1; }; }
                need_has() { printf '%s\n' "$capt" | grep -qF -- "$2" || { echo "FAIL $1: missing text: $2"; printf '%s\n' "$capt"; exit 1; }; }

                # 1) real mode as non-root → root-gate die (record still
                #    written: the header promises one from early deaths).
                run; need_rc root-gate 1; need_has root-gate "real-repo mode needs root"
                R=$(ls -1t "$XDG_STATE_HOME"/borg-restore-drill/drill-*.log | head -1)
                grep -qF "result           : FAIL" "$R" || { echo "FAIL root-gate: no FAIL record"; cat "$R"; exit 1; }

                # 2) bogus --local → die before any repo access
                run --local "$FIX/does-not-exist"; need_rc bogus-local 1; need_has bogus-local "--local repo dir not found"

                # 3) --local repo without a borg 'config' file
                mkdir -p "$FIX/empty-repo"
                run --local "$FIX/empty-repo"; need_rc no-config 1; need_has no-config "no borg 'config' file"

                # 4) real mode, faked root, fixture env file with the
                #    go-live PLACEHOLDER → tripwire die
                ENVF="$FIX/borg-env"; printf 'BORG_REPO=ssh://PLACEHOLDER@example:23/./repo\n' > "$ENVF"
                export BORG_ENV_FILE="$ENVF" STUB_ROOT=1
                run; need_rc placeholder 1; need_has placeholder "go-live placeholder"

                # 5) real mode, non-placeholder repo → the
                #    /run/secrets/* existence checks fail (mountpoint
                #    gate's direct predecessor; see header note)
                printf 'BORG_REPO=ssh://user@host.example:23/./repo\n' > "$ENVF"
                run; need_rc secrets-missing 1; need_has secrets-missing "/run/secrets/borg_password missing"
                unset BORG_ENV_FILE STUB_ROOT

                # 6) happy path: --local against a stub repo → PASS,
                #    subset extracted + byte-verified, record says PASS
                REPO="$FIX/repo"; mkdir -p "$REPO"; : > "$REPO/config"
                run --local "$REPO"; need_rc happy-local 0; need_has happy-local "result           : PASS"
                need_has happy-local "etc/hostname"
                R=$(ls -1t "$XDG_STATE_HOME"/borg-restore-drill/drill-*.log | head -1)
                grep -qF "result           : PASS" "$R" || { echo "FAIL happy-local: record not PASS"; cat "$R"; exit 1; }

                # 7) --verify-data deep-integrity branch (stub --help has
                #    no borg2 flag → 1.x --dry-run fallback) + --archive pin
                run --local "$REPO" --verify-data --archive fixture-archive-pinned
                need_rc deep 0; need_has deep "deep-integrity: OK"
                need_has deep "result           : PASS"
                # The stub must have DROPPED the --help probe flag: a
                # dash-prefixed junk file in this script's invoking cwd
                # is exactly the daemon-committed pollution the drop
                # exists to prevent (push-protection breakage class).
                junk="$(ls -A -- . 2>/dev/null | grep -E '^-' || true)"
                [ -z "$junk" ] || { echo "FAIL deep: borg stub wrote flag-shaped junk into the invoking cwd: $junk"; exit 1; }

                # 8) mutation NEGATIVE (2026-09-25 storage TODO): a drill
                #    COPY with the root gate neutered (test → `true`) must
                #    FAIL case 1's assertion — proves this fixture
                #    exercises the real script content instead of passing
                #    vacuously (behavioral twin of negative-test-lints).
                #    Anchor-drift-guarded: a sed that no longer matches
                #    makes the "mutation" a silent no-op phantom, so the
                #    case fails loudly instead.
                MUT="$FIX/borg-restore-drill-mutated.sh"
                sed 's/^\([[:space:]]*\)\[ "\$(id -u)" -eq 0 \]/\1true/' "$DRILL" > "$MUT"
                grep -qF 'true ||' "$MUT" || { echo "FAIL mutation-negative: sed anchor no longer matches the root-gate line — mutation is a no-op"; exit 1; }
                if grep -qF '[ "$(id -u)" -eq 0 ]' "$MUT"; then
                  echo "FAIL mutation-negative: root-gate test still present in mutated copy"
                  exit 1
                fi
                DRILL="$MUT"
                run
                DRILL="$FIX/borg-restore-drill.sh"
                # uid-1000 stub + BORG_ENV_FILE unset → the neutered gate
                # lets the run proceed one gate FURTHER: rc 1 (a die
                # fired) with the env-file message PRESENT and the
                # root-gate message ABSENT — the full inversion of
                # case 1.
                need_rc mutation-negative 1
                if printf '%s\n' "$capt" | grep -qF "real-repo mode needs root"; then
                  echo "FAIL mutation-negative: root-gate die still fired on the mutated copy — fixture insensitive to script content"
                  printf '%s\n' "$capt"
                  exit 1
                fi
                need_has mutation-negative "rendered borg env not readable"

                echo "PASS: borg-restore-drill fixture (root-gate, bogus-local, no-config, placeholder, secrets-missing, happy-local, verify-data, no-junk-cwd, env-pin-drift, mutation-negative)" > "$out"
              ''
          );

        offsite-borg-init-parent =
          let
            pinMessage = "init-parent pin";
            jobModules = [
              inputs.self.nixosModules.integration
              inputs.sops-nix.nixosModules.sops
              (root + "/platforms/nixos/system/backup.nix")
              {
                services.offsite-borg.enable = true;
                sops.templates."borg-env".content = "BORG_REPO=x";
                sops.templates."borg-env".path = "/run/secrets/rendered/borg-env";
                sops.templates."borg-ssh-key".content = "x\n";
                sops.templates."borg-ssh-key".path = "/run/secrets/borg_ssh_key";
              }
            ];
            jobSystem =
              extra:
              (inputs.nixpkgs.lib.nixosSystem {
                system = "x86_64-linux";
                modules = jobModules ++ extra ++ [ { system.stateVersion = "26.11"; } ];
              });
            pinFailures =
              machine:
              builtins.filter (a: !a.assertion && lib.hasInfix pinMessage a.message) machine.config.assertions;
            control = jobSystem [ ];
            controlFailures = pinFailures control;
            strippedFailures = pinFailures (jobSystem [
              { services.borgbackup.jobs.hetzner.extraInitArgs = lib.mkForce [ ]; }
            ]);
            jobStart = control.config.systemd.services.borgbackup-job-hetzner.serviceConfig.ExecStart;
            jobStartScript = lib.removeSuffix " " jobStart;
            mustHold = condition: message: lib.throwIfNot condition message true;
            pinGuards = [
              (mustHold (controlFailures == [ ])
                "offsite-borg-init-parent: the init-parent pin fires on the unmodified module: ${
                  toString (map (a: a.message) controlFailures)
                }"
              )
              (mustHold (strippedFailures != [ ])
                "offsite-borg-init-parent: the init-parent pin is silent after --make-parent-dirs is stripped from extraInitArgs"
              )
              (mustHold (lib.hasInfix "--make-parent-dirs" (builtins.head strippedFailures).message) "offsite-borg-init-parent: the fired pin message does not name --make-parent-dirs")
              (mustHold (lib.hasPrefix "/nix/store/" jobStartScript) "offsite-borg-init-parent: ExecStart is not a store path: ${jobStartScript}")
            ];
          in
          builtins.deepSeq pinGuards (
            pkgs.runCommand "offsite-borg-init-parent"
              {
                nativeBuildInputs = with pkgs; [
                  bash
                  coreutils
                  gnugrep
                  gnused
                ];
                inherit jobStartScript;
              }
              ''
                set -euo pipefail
                FIX=$(mktemp -d)
                mkdir -p "$FIX/stub" "$FIX/home" "$FIX/cache" "$FIX/config"
                export HOME="$FIX/home"
                printf 'fixture-passphrase\n' > "$FIX/passphrase"
                export BORG_PASSCOMMAND="cat $FIX/passphrase"
                export BORG_CACHE_DIR="$FIX/cache" BORG_CONFIG_DIR="$FIX/config"
                REAL_BORG=${lib.getExe pkgs.borgbackup}
                cat > "$FIX/stub/borg" <<STUB
                #!/bin/sh
                case "\$1" in
                  list|init) printf '%s\n' "\$*" >> "$FIX/calls.log"; exec "$REAL_BORG" "\$@" ;;
                  *) printf '%s\n' "\$1" >> "$FIX/calls.log"; exit 0 ;;
                esac
                STUB
                chmod +x "$FIX/stub/borg"
                export PATH="$FIX/stub:$PATH"

                INNER=$(sed -n 's/^exec \(.*\)$/\1/p' "$jobStartScript")
                test -f "$INNER"
                grep -qx 'extraInitArgs=(--make-parent-dirs)' "$INNER"
                sed 's/(--make-parent-dirs)/()/' "$INNER" > "$FIX/inner-no-flag"
                cmp -s "$INNER" "$FIX/inner-no-flag" && {
                  echo "FAIL offsite-borg-init-parent: the flag-stripping sed changed nothing (anchor drift)"
                  exit 1
                }

                : > "$FIX/calls.log"
                export BORG_REPO="$FIX/missing-parent/repo"
                bash "$jobStartScript"
                test -f "$BORG_REPO/config"
                grep -qx 'list' "$FIX/calls.log"
                grep -qx 'init --encryption repokey-blake2 --make-parent-dirs' "$FIX/calls.log"
                grep -qx 'create' "$FIX/calls.log"

                : > "$FIX/calls.log"
                export BORG_REPO="$FIX/missing-parent-2/repo"
                if bash "$FIX/inner-no-flag" > "$FIX/negative.log" 2>&1; then
                  echo "FAIL offsite-borg-init-parent: the job script without the flag created the repository"
                  exit 1
                fi
                grep -i 'parent path of the repo directory' "$FIX/negative.log"
                test ! -e "$FIX/missing-parent-2"
                grep -qx 'init --encryption repokey-blake2' "$FIX/calls.log"

                echo "PASS: offsite-borg init-parent (pin control, pin fires when the flag is stripped, job script creates a missing parent, flag-stripped copy fails)" > "$out"
              ''
          );

        # Mount audit of the offsite-borg module (2026-12-10): borg crosses
        # filesystem boundaries inside a backed-up path, so a mount there
        # joins the archive unless the exclude list covers it. The first
        # seed read an 8 TiB sparse Docker image behind a mount under the
        # home path and began uploading the disk it sat on. Eval legs on
        # the same minimal system as offsite-borg-init-parent: control (no
        # mount under a backed-up path), an unclassified mount fails the
        # audit naming it, a mount listed in crossedMounts passes, a mount
        # under an excluded parent passes, the real ~/tmp mount passes on
        # the default excludes. Builder leg: the rendered excludefile
        # carries the two mount-point excludes.
        offsite-borg-mount-audit =
          let
            pinMessage = "mount audit";
            jobModules = [
              inputs.self.nixosModules.integration
              inputs.sops-nix.nixosModules.sops
              (root + "/platforms/nixos/system/backup.nix")
              {
                services.offsite-borg.enable = true;
                sops.templates."borg-env".content = "BORG_REPO=x";
                sops.templates."borg-env".path = "/run/secrets/rendered/borg-env";
                sops.templates."borg-ssh-key".content = "x\n";
                sops.templates."borg-ssh-key".path = "/run/secrets/borg_ssh_key";
              }
            ];
            jobSystem =
              extra:
              (inputs.nixpkgs.lib.nixosSystem {
                system = "x86_64-linux";
                modules = jobModules ++ extra ++ [ { system.stateVersion = "26.11"; } ];
              });
            pinFailures =
              machine:
              builtins.filter (a: !a.assertion && lib.hasInfix pinMessage a.message) machine.config.assertions;
            mustHold = condition: message: lib.throwIfNot condition message true;
            mountAt = path: {
              fileSystems.${path} = {
                device = "tmpfs";
                fsType = "tmpfs";
              };
            };
            crossed = "/mnt/pool/services/immich/library";
            control = jobSystem [ ];
            controlFailures = pinFailures control;
            unclassifiedFailures = pinFailures (jobSystem [ (mountAt "/home/lars/models") ]);
            crossedFailures = pinFailures (jobSystem [
              (mountAt crossed)
              { services.offsite-borg.crossedMounts = [ crossed ]; }
            ]);
            nestedFailures = pinFailures (jobSystem [ (mountAt "/home/lars/.cache/nix") ]);
            realMountFailures = pinFailures (jobSystem [ (mountAt "/home/lars/tmp") ]);
            jobStartScript = lib.removeSuffix " " control.config.systemd.services.borgbackup-job-hetzner.serviceConfig.ExecStart;
            pinGuards = [
              (mustHold (controlFailures == [ ])
                "offsite-borg-mount-audit: the mount audit fires with no mount under a backed-up path: ${
                  toString (map (a: a.message) controlFailures)
                }"
              )
              (mustHold
                (
                  unclassifiedFailures != [ ]
                  && lib.hasInfix "/home/lars/models (under /home/lars)" (builtins.head unclassifiedFailures).message
                )
                "offsite-borg-mount-audit: a mount under a backed-up path that is neither excluded nor crossed did not fail the audit naming it: ${
                  toString (map (a: a.message) unclassifiedFailures)
                }"
              )
              (mustHold (crossedFailures == [ ])
                "offsite-borg-mount-audit: a mount listed in crossedMounts failed the audit: ${
                  toString (map (a: a.message) crossedFailures)
                }"
              )
              (mustHold (nestedFailures == [ ])
                "offsite-borg-mount-audit: a mount under an excluded parent failed the audit: ${
                  toString (map (a: a.message) nestedFailures)
                }"
              )
              (mustHold (realMountFailures == [ ])
                "offsite-borg-mount-audit: the ~/tmp mount failed the audit on the default excludes: ${
                  toString (map (a: a.message) realMountFailures)
                }"
              )
              (mustHold (lib.hasPrefix "/nix/store/" jobStartScript) "offsite-borg-mount-audit: ExecStart is not a store path: ${jobStartScript}")
            ];
          in
          builtins.deepSeq pinGuards (
            pkgs.runCommand "offsite-borg-mount-audit"
              {
                nativeBuildInputs = with pkgs; [
                  bash
                  coreutils
                  gnugrep
                  gnused
                ];
                inherit jobStartScript;
              }
              ''
                set -euo pipefail
                INNER=$(sed -n 's/^exec \(.*\)$/\1/p' "$jobStartScript")
                test -f "$INNER"
                EXCLUDEFILE=$(sed -n 's/^ *--exclude-from \([^ ]*\) .*$/\1/p' "$INNER")
                test -f "$EXCLUDEFILE"
                for mountPoint in /home/lars/tmp /home/lars/mnt; do
                  grep -qxF "$mountPoint" "$EXCLUDEFILE" || {
                    echo "FAIL offsite-borg-mount-audit: $EXCLUDEFILE lacks $mountPoint"
                    exit 1
                  }
                done
                echo "PASS: offsite-borg mount audit (control, unclassified mount fails naming it, crossed and nested mounts pass, rendered excludefile carries the mount excludes)" > "$out"
              ''
          );

        # root-prune-guard.sh decides a live prune from a df parse (the
        # 10-02 06:33 dnsblockd SIGBUS/ENOSPC outage class fix). A
        # threshold or parse regression either NEVER prunes (the empty
        # ladder rung again: 93% alert -> nothing -> 100% -> outage) or
        # prunes below the band (needless churn). PATH stubs for
        # df/btrbk + real coreutils/gawk; runs the REAL committed
        # script (pre-deploy-metrics-selftest staging shape). Covers:
        # below-threshold no-fire, the strict >90 boundary (90 = off,
        # 91 = fire), the exact btrbk invocation, failing-prune
        # recording (exit recorded, unit still 0, prom still written).
        root-prune-guard-fixture =
          pkgs.runCommand "root-prune-guard-fixture"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils-full
                gawk
                gnugrep
              ];
            }
            ''
              scratch=$(mktemp -d)
              stubs="$scratch/stubs"
              mkdir -p "$stubs"

              cat > "$stubs/df" <<'EOF'
              #!/usr/bin/env bash
              echo "Filesystem 1024-blocks Used Available Capacity Mounted"
              echo "overlay 1000 $DF_USED $DF_AVAIL 0% /"
              EOF
              cat > "$stubs/btrbk" <<'EOF'
              #!/usr/bin/env bash
              echo "$*" >> "$BTRBK_LOG"
              exit "$BTRBK_RC"
              EOF
              chmod +x "$stubs/df" "$stubs/btrbk"
              patchShebangs "$stubs/df" "$stubs/btrbk"

              run_case() {
                case_name="$1"
                expect_fired="$2"
                expect_rc="$3"
                rm -f "$scratch/out.prom" "$scratch/btrbk.log"
                guard_rc=0
                DF_USED="$df_used" DF_AVAIL="$df_avail" BTRBK_RC="$btrbk_rc" \
                  BTRBK_LOG="$scratch/btrbk.log" \
                  ROOT_PRUNE_GUARD_OUT="$scratch/out.prom" \
                  PATH="$stubs:$PATH" \
                  bash ${root}/scripts/root-prune-guard.sh || guard_rc=$?
                [ "$guard_rc" -eq 0 ] \
                  || { echo "FAIL ($case_name): guard exited $guard_rc (contract: always 0)"; exit 1; }
                grep -Fx "root_prune_guard_fired $expect_fired" "$scratch/out.prom" \
                  || { echo "FAIL ($case_name): fired != $expect_fired"; cat "$scratch/out.prom"; exit 1; }
                grep -Fx "root_prune_guard_prune_exit $expect_rc" "$scratch/out.prom" \
                  || { echo "FAIL ($case_name): prune_exit != $expect_rc"; cat "$scratch/out.prom"; exit 1; }
                grep -Fx "root_prune_guard_usage_pct $pct" "$scratch/out.prom" \
                  || { echo "FAIL ($case_name): usage_pct != $pct"; cat "$scratch/out.prom"; exit 1; }
              }

              # Below threshold: no prune, metrics still written.
              df_used=50; df_avail=50; btrbk_rc=0; pct=50
              run_case "below-threshold" 0 0
              [ -s "$scratch/btrbk.log" ] && { echo "FAIL: btrbk invoked below threshold"; exit 1; }

              # Boundary: 90% is NOT > 90 — strict comparison.
              df_used=90; df_avail=10; btrbk_rc=0; pct=90
              run_case "at-90-no-fire" 0 0
              [ -s "$scratch/btrbk.log" ] && { echo "FAIL: btrbk invoked at exactly 90"; exit 1; }

              # 91%: fires, exact invocation contract.
              df_used=91; df_avail=9; btrbk_rc=0; pct=91
              run_case "over-90-fires" 1 0
              grep -Fx -- "-c /etc/btrbk/root.conf prune" "$scratch/btrbk.log" \
                || { echo "FAIL: wrong btrbk invocation"; cat "$scratch/btrbk.log"; exit 1; }

              # Failing prune: exit recorded, script still 0, prom fresh.
              df_used=95; df_avail=5; btrbk_rc=7; pct=95
              run_case "prune-failure-recorded" 1 7

              touch $out
            '';

        # T-02 (2026-11-03 storage-pareto plan): behavioral fixture for
        # scripts/btrbk-data-gate.sh — the btrbk-data ExecStartPre
        # contract. Leg 1 (EIO, since 2026-09-11): marker absent → local
        # snapshot + retention prune STILL run (the /data rollback tier
        # must never miss a night), then exit 1 (the deliberate
        # tripwire). Leg 2 (exclude-rot, 2026-11-03): /data/ai +
        # SteamLibrary + gcs-staging must be SUBVOLUMES before any pool
        # send (owner doctrine: NEVER pool-backup re-downloadable AI
        # models) — rot is a WARNING while the EIO gate holds (send dead
        # anyway) and a HARD tripwire (exit 1, ZERO btrbk invocation)
        # once /data/.repair-done exists (the T05 repair lifts the EIO
        # gate; a rotted exclude must never send ~650G of models). A path
        # ABSENT entirely reads as clean (the T12 purge shape). PATH
        # stubs for btrfs/btrbk (root-prune-guard-fixture shape,
        # BTRBK_DATA_GATE_ROOT + SUBVOLS_OK env). MUTATION NEGATIVE
        # (borg-restore-drill precedent): a copy with one exclude name
        # drift-stripped must PASS the send-path the real script refuses
        # — proves the fixture exercises real script content
        # (anchor-drift-guarded). The let-guard pins the ExecStartPre
        # WIRING (the stray-attrname class: an unwired gate guards
        # nothing — negative leg datagate/execstartpre-dropped).
        btrbk-data-gate-fixture =
          let
            cfg = inputs.self.nixosConfigurations.evo-x2.config;
            execStartPre = cfg.systemd.services.btrbk-data.serviceConfig.ExecStartPre or null;
            exeList =
              if execStartPre == null then
                [ ]
              else if builtins.isString execStartPre then
                [ execStartPre ]
              else
                execStartPre;
            contractGuards =
              lib.throwIfNot (execStartPre != null && lib.any (e: lib.hasInfix "btrbk-data-gate" e) exeList)
                "btrbk-data-gate-fixture: btrbk-data.service ExecStartPre must run the btrbk-data-gate script — without it neither the EIO tripwire nor the exclude-rot guard can fire"
                true;
          in
          builtins.deepSeq contractGuards (
            pkgs.runCommand "btrbk-data-gate-fixture"
              {
                nativeBuildInputs = with pkgs; [
                  bash
                  coreutils-full
                  gnugrep
                  gnused
                ];
              }
              ''
                set -euo pipefail
                scratch=$(mktemp -d)
                mkdir -p "$scratch/bin" "$scratch/data"
                for d in ai SteamLibrary gcs-staging; do
                  mkdir -p "$scratch/data/$d"
                done

                cat > "$scratch/bin/btrfs" <<'EOF'
                #!/usr/bin/env bash
                # subvolume show <path>: rc 0 iff the basename is in $SUBVOLS_OK
                name="''${3##*/}"
                case " $SUBVOLS_OK " in *" $name "*) exit 0 ;; esac
                exit 1
                EOF
                cat > "$scratch/bin/btrbk" <<'EOF'
                #!/usr/bin/env bash
                echo "$*" >> "$BTRBK_LOG"
                exit 0
                EOF
                chmod +x "$scratch/bin/btrfs" "$scratch/bin/btrbk"
                # Sandbox has no /usr/bin/env — rewrite the shebangs to the
                # store bash (root-prune-guard-fixture shape; without this
                # every stub exec fails silently and the log never appears).
                patchShebangs "$scratch/bin/btrfs" "$scratch/bin/btrbk"

                GATE=${root}/scripts/btrbk-data-gate.sh

                # run_gate <script> <subvols_ok> — sets rc + capt; resets btrbk.log.
                run_gate() {
                  rm -f "$scratch/btrbk.log"
                  rc=0
                  capt=$(BTRBK_DATA_GATE_ROOT="$scratch/data" \
                    SUBVOLS_OK="$2" BTRBK_LOG="$scratch/btrbk.log" \
                    PATH="$scratch/bin:$PATH" \
                    bash "$1" 2>&1) || rc=$?
                }
                has() { printf '%s\n' "$capt" | grep -q -- "$1"; }

                ALL="ai SteamLibrary gcs-staging"

                # 1. EIO + clean excludes: rc=1, EIO ACTIVE, snapshot+prune
                #    ran, NO rot line.
                rm -f "$scratch/data/.repair-done"
                run_gate "$GATE" "$ALL"
                [ "$rc" -eq 1 ] || { echo "FAIL eio+clean: rc=$rc (want 1)"; exit 1; }
                has "EIO repair gate ACTIVE" || { echo "FAIL eio+clean: ACTIVE line missing"; exit 1; }
                grep -q -- "-c /etc/btrbk/data.conf snapshot" "$scratch/btrbk.log" || { echo "FAIL eio+clean: local snapshot leg missing"; exit 1; }
                grep -q -- "-c /etc/btrbk/data.conf prune" "$scratch/btrbk.log" || { echo "FAIL eio+clean: prune leg missing"; exit 1; }
                ! has "EXCLUDE-ROT" || { echo "FAIL eio+clean: unexpected rot line"; exit 1; }

                # 2. EIO + rotted SteamLibrary: rc=1, WARNING present,
                #    cheap tier STILL runs (rollback tier unaffected).
                run_gate "$GATE" "ai gcs-staging"
                [ "$rc" -eq 1 ] || { echo "FAIL eio+rot: rc=$rc (want 1)"; exit 1; }
                has "EXCLUDE-ROT WARNING" || { echo "FAIL eio+rot: exclude-rot WARNING expected"; exit 1; }
                grep -q -- "-c /etc/btrbk/data.conf snapshot" "$scratch/btrbk.log" || { echo "FAIL eio+rot: cheap tier skipped"; exit 1; }

                # 3. EIO + gcs-staging ABSENT (T12 purge shape): clean, no
                #    WARNING.
                rmdir "$scratch/data/gcs-staging"
                run_gate "$GATE" "ai SteamLibrary"
                [ "$rc" -eq 1 ] || { echo "FAIL eio+absent: rc=$rc (want 1)"; exit 1; }
                ! has "EXCLUDE-ROT" || { echo "FAIL eio+absent: absent path must read clean"; exit 1; }
                mkdir -p "$scratch/data/gcs-staging"

                # 4. Send path (repair done) + clean: rc=0; the gate is a
                #    pure precheck — btrbk NEVER invoked from the gate.
                touch "$scratch/data/.repair-done"
                run_gate "$GATE" "$ALL"
                [ "$rc" -eq 0 ] || { echo "FAIL send+clean: rc=$rc (want 0)"; exit 1; }
                [ -s "$scratch/btrbk.log" ] && { echo "FAIL send+clean: gate must not invoke btrbk"; exit 1; }

                # 5. Send path + rotted SteamLibrary: rc=1 TRIPWIRE, ZERO
                #    btrbk invocation (refuse before any byte is read).
                run_gate "$GATE" "ai gcs-staging"
                [ "$rc" -eq 1 ] || { echo "FAIL send+rot: gate must refuse (rc=1), got $rc"; exit 1; }
                has "EXCLUDE-ROT TRIPWIRE" || { echo "FAIL send+rot: tripwire line missing"; exit 1; }
                [ -s "$scratch/btrbk.log" ] && { echo "FAIL send+rot: refused send must invoke nothing"; exit 1; }

                # 6. Mutation negative: drift-strip one exclude name from a
                #    COPY (anchor-guarded) — the mutated gate must PASS the
                #    send+rot env the real script refuses (fixture
                #    sensitivity to script content). Env rots gcs-staging
                #    (present dir, absent from SUBVOLS_OK); the mutated
                #    script no longer looks at it.
                mutated="$scratch/gate-mutated.sh"
                sed 's|gcs-staging|gcs-stagingX|g' "$GATE" > "$mutated"
                grep -q "gcs-stagingX" "$mutated" || { echo "FAIL mutation-negative: sed anchor did not hit"; exit 1; }
                run_gate "$mutated" "ai SteamLibrary"
                [ "$rc" -eq 0 ] || { echo "FAIL mutation-negative: mutated gate should pass (fixture insensitive to script content)"; exit 1; }
                ! has "EXCLUDE-ROT" || { echo "FAIL mutation-negative: mutated gate still warns"; exit 1; }

                echo "PASS: btrbk-data-gate fixture (eio clean/rot/absent, send clean/rot, mutation-negative, ExecStartPre wiring)" > $out
              ''
          );

        # 2026-11-28 (the eight-night btrbk-root starvation), generalized
        # 2026-11-29 to every catch-up leg: the first ExecCondition leg of a
        # btrbk service with a catch-up timer decides whether an hourly
        # offer is owed. A nightly slot is served when EVERY subvolume of
        # the leg has a snapshot stamped at or after it and, for a sending
        # leg, a received pool backup stamped at or after it; a unit whose
        # last run FAILED stands down (one alert per failure, not one an
        # hour). Pure filesystem plus a pinned clock (--now) and a systemctl
        # stub (SYSTEMCTL): no other stubs. Covers a sending leg (one and
        # two subvolumes), a snapshot-only leg (--no-target), nothing there,
        # a pool send that died after the snapshot, a catch-up that served
        # the night, unparseable names, the slot boundary from both sides
        # (23:30 with and without tonight's run, 00:20 next day), the usage
        # exits, the failed-unit stand-down, and three MUTATION NEGATIVES
        # (pool leg dropped, only the first subvolume checked, stand-down
        # dropped): each mutant must flip the verdict of its case, while a
        # comment-only control gives the real verdict. The let-guards pin
        # the WIRING on evo-x2 for every leg: both ExecCondition legs in
        # order with the leg's own --name, the arguments derived from the
        # instance settings, and the catch-up timer aiming at the unit
        # (the stray-attrname class: an unwired leg guards nothing).
        btrbk-freshness-fixture =
          let
            cfg = inputs.self.nixosConfigurations.evo-x2.config;
            # What the freshness leg of a unit must carry (an independent
            # oracle for the derivation from the instance settings).
            expectedArgs = {
              btrbk-root = [
                "--slot 23:00"
                "--prefix @ "
                "--target-dir /mnt/pool/backups/root"
              ]
              ++ lib.optionals (cfg.services.hermes.enable or false) [ "--prefix @home-hermes " ];
              btrbk-projects = [
                "--slot 23:10"
                "--prefix projects "
                "--target-dir /mnt/pool/backups/projects-subvol"
              ];
              btrbk-pool = [
                "--slot 23:45"
                "--no-target"
              ]
              ++ map (sub: "--prefix ${lib.last (lib.splitString "/" sub)} ") (
                builtins.attrNames cfg.services.btrbk.instances.pool.settings.volume."/mnt/pool".subvolume
              );
            };
            legGuard =
              unit:
              let
                conditions = lib.toList (cfg.systemd.services.${unit}.serviceConfig.ExecCondition or [ ]);
                catchup = cfg.systemd.timers."${unit}-catchup" or null;
                freshness = builtins.elemAt conditions 0;
              in
              lib.throwIfNot
                (
                  builtins.length conditions == 2
                  && lib.hasInfix "btrbk-freshness-exec --name ${unit} " freshness
                  && lib.all (arg: lib.hasInfix arg freshness) expectedArgs.${unit}
                  && lib.hasInfix "btrbk-admission --name ${unit}" (builtins.elemAt conditions 1)
                )
                "btrbk-freshness-fixture: ${unit}.service must run two ExecCondition legs in this order, the first with ${
                  lib.concatStringsSep " / " expectedArgs.${unit}
                }: btrbk-freshness, then btrbk-admission --name ${unit}"
                (
                  lib.throwIfNot
                    (
                      catchup != null
                      && catchup.timerConfig.Unit or null == "${unit}.service"
                      && builtins.elem "timers.target" (catchup.wantedBy or [ ])
                      && lib.hasInfix " 00..22:" (catchup.timerConfig.OnCalendar or "")
                      && lib.hasSuffix ":00" catchup.timerConfig.OnCalendar
                      && catchup.timerConfig.OnBootSec or null == "10min"
                    )
                    "btrbk-freshness-fixture: ${unit}-catchup.timer must exist, trigger ${unit}.service, be wanted by timers.target, keep its offers out of the 23 h nightly cluster (OnCalendar 00..22) and carry the boot-settled offer (OnBootSec 10min)"
                    true
                );
            wiringGuards = map legGuard [
              "btrbk-root"
              "btrbk-projects"
              "btrbk-pool"
            ];
          in
          builtins.deepSeq wiringGuards (
            pkgs.runCommand "btrbk-freshness-fixture"
              {
                nativeBuildInputs = with pkgs; [
                  bash
                  coreutils-full
                  findutils
                  gnugrep
                ];
              }
              ''
                set -euo pipefail
                scratch=$(mktemp -d)
                mkdir -p "$scratch/snap" "$scratch/pool"
                GATE=${root}/scripts/btrbk-freshness.sh

                # systemctl stand-in: prints the state the case asks for.
                stub="$scratch/systemctl-stub"
                printf '#!/bin/sh\n[ "''${STUB_FAIL:-0}" = 1 ] && exit 1\necho "''${STUB_STATE:-inactive}"\n' > "$stub"
                chmod +x "$stub"

                # One shared clock for the fixture and the gate: the gate's
                # slot arithmetic runs in the builder's zone, the pinned
                # instants are built in the same zone.
                NOW_MORNING=$(date -d "2026-11-28 10:00" +%s)
                NOW_AFTER_SLOT=$(date -d "2026-11-28 23:30" +%s)
                NOW_PAST_MIDNIGHT=$(date -d "2026-11-29 00:20" +%s)

                reset() {
                  find "$scratch/snap" "$scratch/pool" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
                }
                # serve <snapshot name> <pool backup name>
                serve() {
                  mkdir -p "$scratch/snap/$1" "$scratch/pool/$2"
                }
                # snaponly <snapshot name>
                snaponly() {
                  mkdir -p "$scratch/snap/$1"
                }
                # judge <label> <want-rc> <captured output> <rc> <line the output must carry>
                judge() {
                  if [ "$4" -ne "$2" ]; then
                    echo "FAIL $1: rc=$4 (want $2): $3"
                    exit 1
                  fi
                  if ! grep -qF -- "$5" <<< "$3"; then
                    echo "FAIL $1: output lacks [$5]: $3"
                    exit 1
                  fi
                  echo "PASS $1"
                }
                # run_leg <label> <script> <now> <want-rc> <must-carry> [gate args...]
                run_leg() {
                  local label="$1" script="$2" now="$3" want="$4" must="$5"
                  shift 5
                  rc=0
                  capt=$(SYSTEMCTL="$stub" bash "$script" --now "$now" --snapshot-dir "$scratch/snap" "$@" 2>&1) || rc=$?
                  judge "$label" "$want" "$capt" "$rc" "$must"
                }
                # run_state <label> <script> <STUB_STATE> <STUB_FAIL> <want-rc> <must-carry> [gate args...]
                run_state() {
                  local label="$1" script="$2" state="$3" stub_fail="$4" want="$5" must="$6"
                  shift 6
                  rc=0
                  capt=$(SYSTEMCTL="$stub" STUB_STATE="$state" STUB_FAIL="$stub_fail" bash "$script" --now "$NOW_MORNING" --snapshot-dir "$scratch/snap" "$@" 2>&1) || rc=$?
                  judge "$label" "$want" "$capt" "$rc" "$must"
                }
                # run_usage <label> <want-rc> [gate args...]
                run_usage() {
                  local label="$1" want="$2"
                  shift 2
                  rc=0
                  SYSTEMCTL="$stub" bash "$GATE" --now "$NOW_MORNING" --snapshot-dir "$scratch/snap" "$@" > /dev/null 2>&1 || rc=$?
                  if [ "$rc" -ne "$want" ]; then
                    echo "FAIL $label: rc=$rc (want $want)"
                    exit 1
                  fi
                  echo "PASS $label"
                }

                # The three leg shapes of evo-x2: root (two subvolumes, both
                # sent to the pool), projects (one subvolume, sent), pool
                # (snapshot-only, several subvolumes).
                ROOT=(--name btrbk-root --slot 23:00 --prefix @ --prefix @home-hermes --target-dir "$scratch/pool")
                PROJECTS=(--name btrbk-projects --slot 23:10 --prefix projects --target-dir "$scratch/pool")
                POOL=(--name btrbk-pool --slot 23:45 --prefix immich --prefix paperless --no-target)

                reset
                serve "@.20261127T2300" "@.20261127T2300"
                serve "@home-hermes.20261127T2300" "@home-hermes.20261127T2300"
                run_leg both-subvolumes-served "$GATE" "$NOW_MORNING" 1 \
                  "SKIP: btrbk-root - @ snapshot 2026-11-27 23:00, @ pool backup 2026-11-27 23:00; @home-hermes snapshot 2026-11-27 23:00, @home-hermes pool backup 2026-11-27 23:00: the nightly slot 2026-11-27 23:00 is served" \
                  "''${ROOT[@]}"

                reset
                serve "@.20261127T2300" "@.20261127T2300"
                run_leg second-subvolume-missing "$GATE" "$NOW_MORNING" 0 \
                  "RUN OWED: btrbk-root - @ snapshot 2026-11-27 23:00, @ pool backup 2026-11-27 23:00; @home-hermes snapshot none, @home-hermes pool backup none: the nightly slot 2026-11-27 23:00 is not served (1 of 2 subvolumes)" \
                  "''${ROOT[@]}"

                reset
                serve "@.20261127T2300" "@.20261126T2300"
                serve "@home-hermes.20261127T2300" "@home-hermes.20261127T2300"
                run_leg pool-send-died "$GATE" "$NOW_MORNING" 0 \
                  "RUN OWED: btrbk-root - @ snapshot 2026-11-27 23:00, @ pool backup 2026-11-26 23:00" \
                  "''${ROOT[@]}"

                reset
                snaponly "@.20261128T0315"
                serve "@home-hermes.20261128T0315" "@home-hermes.20261128T0315"
                run_leg one-pool-copy-missing "$GATE" "$NOW_MORNING" 0 \
                  "@ snapshot 2026-11-28 03:15, @ pool backup none" \
                  "''${ROOT[@]}"

                reset
                run_leg nothing-there "$GATE" "$NOW_MORNING" 0 \
                  "@ snapshot none, @ pool backup none; @home-hermes snapshot none, @home-hermes pool backup none" \
                  "''${ROOT[@]}"

                reset
                serve "@.20261128T0315" "@.20261128T0315"
                serve "@home-hermes.20261128T0315" "@home-hermes.20261128T0315"
                run_leg catchup-served-the-night "$GATE" "$NOW_MORNING" 1 \
                  "@ snapshot 2026-11-28 03:15, @ pool backup 2026-11-28 03:15" \
                  "''${ROOT[@]}"

                reset
                mkdir -p "$scratch/snap/@.manual" "$scratch/pool/@.20261127T2300"
                serve "@home-hermes.20261127T2300" "@home-hermes.20261127T2300"
                run_leg unparseable-name-ignored "$GATE" "$NOW_MORNING" 0 \
                  "@ snapshot none, @ pool backup 2026-11-27 23:00" \
                  "''${ROOT[@]}"

                reset
                serve "@.20261127T2300" "@.20261127T2300"
                serve "@home-hermes.20261127T2300" "@home-hermes.20261127T2300"
                run_leg tonight-not-served "$GATE" "$NOW_AFTER_SLOT" 0 \
                  "the nightly slot 2026-11-28 23:00 is not served" "''${ROOT[@]}"
                run_leg past-midnight-tonight-missed "$GATE" "$NOW_PAST_MIDNIGHT" 0 \
                  "the nightly slot 2026-11-28 23:00 is not served" "''${ROOT[@]}"

                reset
                serve "@.20261128T2307" "@.20261128T2307"
                serve "@home-hermes.20261128T2307" "@home-hermes.20261128T2307"
                run_leg nightly-ran-late "$GATE" "$NOW_AFTER_SLOT" 1 \
                  "the nightly slot 2026-11-28 23:00 is served" "''${ROOT[@]}"
                run_leg past-midnight-same-state "$GATE" "$NOW_PAST_MIDNIGHT" 1 \
                  "the nightly slot 2026-11-28 23:00 is served" "''${ROOT[@]}"

                reset
                serve "projects.20261128T2312" "projects.20261128T2312"
                run_leg projects-served "$GATE" "$NOW_PAST_MIDNIGHT" 1 \
                  "SKIP: btrbk-projects - projects snapshot 2026-11-28 23:12, projects pool backup 2026-11-28 23:12: the nightly slot 2026-11-28 23:10 is served" \
                  "''${PROJECTS[@]}"

                reset
                serve "projects.20261128T2312" "projects.20261127T2310"
                run_leg projects-pool-died "$GATE" "$NOW_PAST_MIDNIGHT" 0 \
                  "RUN OWED: btrbk-projects - projects snapshot 2026-11-28 23:12, projects pool backup 2026-11-27 23:10: the nightly slot 2026-11-28 23:10 is not served (1 of 1 subvolumes)" \
                  "''${PROJECTS[@]}"

                reset
                snaponly "immich.20261128T2346"
                snaponly "paperless.20261128T2346"
                run_leg snapshot-only-served "$GATE" "$NOW_PAST_MIDNIGHT" 1 \
                  "SKIP: btrbk-pool - immich snapshot 2026-11-28 23:46; paperless snapshot 2026-11-28 23:46: the nightly slot 2026-11-28 23:45 is served" \
                  "''${POOL[@]}"

                reset
                snaponly "immich.20261128T2346"
                run_leg snapshot-only-one-subvolume-missing "$GATE" "$NOW_PAST_MIDNIGHT" 0 \
                  "RUN OWED: btrbk-pool - immich snapshot 2026-11-28 23:46; paperless snapshot none: the nightly slot 2026-11-28 23:45 is not served (1 of 2 subvolumes)" \
                  "''${POOL[@]}"

                reset
                run_usage usage-no-target-mode 64 --name btrbk-root --slot 23:00 --prefix @ --prefix @home-hermes
                run_usage usage-both-target-modes 64 "''${ROOT[@]}" --no-target
                run_usage usage-bad-now 64 --name x --slot 23:00 --prefix @ --no-target --now abc
                run_usage usage-bad-slot 64 --name x --slot 25:99 --prefix @ --no-target
                run_usage usage-no-prefix 64 --name x --slot 23:00 --no-target
                run_usage usage-unknown-option 64 --name x --slot 23:00 --prefix @ --no-target --bogus

                reset
                run_state stand-down-while-failed "$GATE" failed 0 1 \
                  "SKIP: btrbk-root - its last run FAILED (OnFailure toasted): the catch-up stands down" \
                  "''${ROOT[@]}"
                run_state stand-down-inactive-offered "$GATE" inactive 0 0 "RUN OWED" "''${ROOT[@]}"
                run_state stand-down-activating-offered "$GATE" activating 0 0 "RUN OWED" "''${ROOT[@]}"
                run_state stand-down-unreadable-state-offered "$GATE" "" 1 0 "RUN OWED" "''${ROOT[@]}"

                # Mutation negative 1: a copy that no longer looks at the
                # pool leg must SKIP the pool-died state (rc 1) the real
                # script reports as owed. Anchor-guarded: the copy must
                # differ from the gate, or the leg says nothing.
                mutated="$scratch/freshness-pool-leg-dropped.sh"
                sed 's/if ! served "$target_epoch"; then/if false; then/' "$GATE" > "$mutated"
                if ! grep -qF 'if false; then' "$mutated"; then
                  echo "FAIL mutation-negative: the pool-leg sed anchor did not hit"
                  exit 1
                fi
                reset
                serve "@.20261127T2300" "@.20261126T2300"
                serve "@home-hermes.20261127T2300" "@home-hermes.20261127T2300"
                run_leg mutation-pool-leg-dropped-skips "$mutated" "$NOW_MORNING" 1 "is served" "''${ROOT[@]}"

                # Mutation negative 2: a copy that checks only the first
                # subvolume must SKIP the second-subvolume-missing case.
                mutated="$scratch/freshness-first-subvolume-only.sh"
                sed 's/for prefix in "''${PREFIXES\[@\]}"; do/for prefix in "''${PREFIXES[0]}"; do/' "$GATE" > "$mutated"
                if ! grep -qF 'for prefix in "''${PREFIXES[0]}"; do' "$mutated"; then
                  echo "FAIL mutation-negative: the first-subvolume sed anchor did not hit"
                  exit 1
                fi
                reset
                serve "@.20261127T2300" "@.20261127T2300"
                run_leg mutation-first-subvolume-only-skips "$mutated" "$NOW_MORNING" 1 "is served" "''${ROOT[@]}"

                # Mutation negative 3: a copy without the stand-down must
                # OFFER the failed-unit case.
                mutated="$scratch/freshness-stand-down-dropped.sh"
                sed 's/= "failed" \]/= "never-failed" ]/' "$GATE" > "$mutated"
                if ! grep -qF '= "never-failed" ]' "$mutated"; then
                  echo "FAIL mutation-negative: the stand-down sed anchor did not hit"
                  exit 1
                fi
                reset
                run_state mutation-stand-down-dropped-offers "$mutated" failed 0 0 "RUN OWED" "''${ROOT[@]}"

                # Comment-only control: same case as mutation 1, real verdict.
                control="$scratch/freshness-comment-control.sh"
                sed 's|^# btrbk-freshness: first ExecCondition leg|# btrbk-freshness (comment-only control): first ExecCondition leg|' "$GATE" > "$control"
                if ! grep -qF '(comment-only control)' "$control"; then
                  echo "FAIL control: the comment sed anchor did not hit"
                  exit 1
                fi
                reset
                serve "@.20261127T2300" "@.20261126T2300"
                serve "@home-hermes.20261127T2300" "@home-hermes.20261127T2300"
                run_leg comment-control-owes "$control" "$NOW_MORNING" 0 "RUN OWED" "''${ROOT[@]}"

                echo "PASS: btrbk-freshness fixture (sending leg, two subvolumes, snapshot-only, pool died, empty, unparseable, catch-up, slot boundary, usage, stand-down, three mutation negatives, control, ExecCondition + timer wiring of every leg)" > $out
              ''
          );

        # 2026-10-01 plan P2 #5: the scrub-staleness gauges parse
        # `btrfs scrub status` text — a format that CHANGED across
        # btrfs-progs eras (7.1 prints "Scrub started:    %s" AND
        # "Scrub resumed:    %s" for resumed scrubs, both binary-
        # verified to start at column 0). A pattern regression here
        # degrades silently: stale flips to 1 (phantom red) or never
        # flips (dark coverage). This fixture runs the REAL rendered
        # collector against a stub `btrfs` serving synthetic status
        # output for the five semantic branches + the fail-closed
        # absence branch. Output paths are sed-redirected to a
        # scratch dir (the real textfile dir needs root for the
        # final rename-over); the sed touches ONLY hardcoded paths
        # and the PATH export.
        btrfs-scrub-staleness-fixture =
          let
            sys = inputs.self.nixosConfigurations.evo-x2;
            collector = sys.config.systemd.services.btrfs-health.serviceConfig.ExecStart;
          in
          pkgs.runCommand "btrfs-scrub-staleness-fixture"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils-full
                gnugrep
                gnused
                gawk
              ];
            }
            ''
              set -euo pipefail
              FIX=$(mktemp -d)
              mkdir -p "$FIX/bin" "$FIX/fixtures" "$FIX/out" "$FIX/textfile" "$FIX/state-root"

              cat > "$FIX/bin/btrfs" <<'STUBEOF'
              #!${pkgs.bash}/bin/bash
              set -uo pipefail
              # Self-locating: the check shell's FIX is NOT exported, so
              # resolve the fixture root from this script's own path.
              here=$(cd "$(dirname "$0")" && pwd)
              FIX=$(dirname "$here")
              cmd="''${1:-}"; sub="''${2:-}"; mnt="''${3:-}"
              if [ "$cmd" = "scrub" ] && [ "$sub" = "status" ]; then
                if [ -f "$FIX/fixtures/root.fails" ] && [ "$mnt" = "/" ]; then exit 1; fi
                case "$mnt" in
                  /) cat "$FIX/fixtures/root.txt" ;;
                  /data) cat "$FIX/fixtures/data.txt" ;;
                  *) exit 1 ;;
                esac
                exit 0
              fi
              exit 0
              STUBEOF
              chmod +x "$FIX/bin/btrfs"

              sed \
                -e "s#^export PATH=\"#export PATH=\"$FIX/bin:#" \
                -e "s#/var/lib/prometheus-node-exporter/textfile_collectors#$FIX/textfile#g" \
                -e "s#/var/lib/btrfs-health#$FIX/state-root#g" \
                -e "s#/var/lib/memory-emergency-guard/churn-stopped#$FIX/churn-stopped#g" \
                -e "s#/proc/stat#$FIX/proc-stat#g" \
                ${collector} > "$FIX/out/run.sh"
              chmod +x "$FIX/out/run.sh"
              bash -n "$FIX/out/run.sh"

              ctime() { date -d "$1" '+%a %b %e %H:%M:%S %Y'; }
              write_fixture() { # <file> <kind>
                local f="$FIX/fixtures/$1" kind="$2" verb="started"
                [ "$kind" = "resumed-fresh" ] && verb="resumed"
                local d="2 days ago"
                case "$kind" in
                  finished-old) d="11 days ago" ;;
                  running) d="10 minutes ago" ;;
                  interrupted-old) d="12 days ago" ;;
                  interrupted-now) d="30 minutes ago" ;;
                esac
                case "$kind" in
                  unparseable)
                    printf 'UUID:             f\nScrub device:     /dev/fixture (devid 1)\nScrub started:    GARBAGE NOT A DATE\nStatus:           finished\nDuration:         0:02:15\n' > "$f" ;;
                  never)
                    printf 'UUID:             f\nScrub device:     /dev/fixture (devid 1)\nScrub started:    Never started\n' > "$f" ;;
                  running)
                    printf 'UUID:             f\nScrub device:     /dev/fixture (devid 1)\nScrub started:    %s\nStatus:           running\nDuration:         0:01:23 (still running)\n' "$(ctime "$d")" > "$f" ;;
                  interrupted*)
                    printf 'UUID:             f\nScrub device:     /dev/fixture (devid 1)\nScrub started:    %s\nStatus:           interrupted\nDuration:         0:31:07\n' "$(ctime "$d")" > "$f" ;;
                  *)
                    printf 'UUID:             f\nScrub device:     /dev/fixture (devid 1)\nScrub %s:    %s\nStatus:           finished\nDuration:         0:02:15\nTotals:           scrubbed 3.00 GiB with 0 errors\n' "$verb" "$(ctime "$d")" > "$f" ;;
                esac
              }

              FAILS=0
              expect() { # <desc> <egrep-pattern> [invert]
                local desc="$1" pat="$2" inv="''${3:-}"
                if [ "$inv" = "invert" ]; then
                  if grep -qE "$pat" "$FIX/textfile/btrfs.prom" 2>/dev/null; then
                    echo "FAIL (unexpected match): $desc"; FAILS=$((FAILS+1))
                  else
                    echo "PASS: $desc"
                  fi
                elif grep -qE "$pat" "$FIX/textfile/btrfs.prom" 2>/dev/null; then
                  echo "PASS: $desc"
                else
                  echo "FAIL (missing match): $desc"; FAILS=$((FAILS+1))
                fi
              }
              run_collector() {
                "$FIX/out/run.sh" >"$FIX/out/run.log" 2>"$FIX/out/run.err" || true
                grep -E 'btrfs_scrub_(stale|last_completed|staleness_parse_errors)' "$FIX/textfile/btrfs.prom" || true
              }

              echo "=== Run A: root=finished-old(11d) data=finished-fresh(2d) ==="
              write_fixture root.txt finished-old
              write_fixture data.txt finished-fresh
              run_collector
              expect "root stale=1" 'btrfs_scrub_stale\{mount="root"\} 1'
              expect "root last_completed nonzero" 'btrfs_scrub_last_completed_seconds\{mount="root"\} [1-9]'
              expect "data stale=0" 'btrfs_scrub_stale\{mount="data"\} 0'
              expect "data last_completed nonzero" 'btrfs_scrub_last_completed_seconds\{mount="data"\} [1-9]'
              expect "parse_errors=0" 'btrfs_scrub_staleness_parse_errors 0$'

              echo "=== Run B: root=resumed-fresh data=running ==="
              write_fixture root.txt resumed-fresh
              write_fixture data.txt running
              run_collector
              expect "resumed root stale=0 (btrfs-progs prints Scrub resumed:)" 'btrfs_scrub_stale\{mount="root"\} 0'
              expect "resumed root last_completed nonzero" 'btrfs_scrub_last_completed_seconds\{mount="root"\} [1-9]'
              expect "running data stale=0" 'btrfs_scrub_stale\{mount="data"\} 0'
              expect "running data last_completed=0" 'btrfs_scrub_last_completed_seconds\{mount="data"\} 0'
              expect "parse_errors=0" 'btrfs_scrub_staleness_parse_errors 0$'

              echo "=== Run C: root=unparseable-finished data=never-started ==="
              write_fixture root.txt unparseable
              write_fixture data.txt never
              run_collector
              # $-anchored: the HELP comment line contains
              # "parse_errors 1 =" and phantom-matches unanchored.
              expect "parse_errors=1 (fails loud, not silent 0)" 'btrfs_scrub_staleness_parse_errors 1$'
              expect "unparseable root stale=0 (parse_errors owns the failure)" 'btrfs_scrub_stale\{mount="root"\} 0'
              expect "unparseable root last_completed=0" 'btrfs_scrub_last_completed_seconds\{mount="root"\} 0'
              expect "never-started data stale=1" 'btrfs_scrub_stale\{mount="data"\} 1'
              expect "never-started data last_completed=0" 'btrfs_scrub_last_completed_seconds\{mount="data"\} 0'

              echo "=== Run D: root scrub-status FAILS data=finished-fresh ==="
              touch "$FIX/fixtures/root.fails"
              write_fixture root.txt finished-fresh
              write_fixture data.txt finished-fresh
              run_collector
              expect "data stale=0 still emitted" 'btrfs_scrub_stale\{mount="data"\} 0'
              expect "root stale line ABSENT (fail-closed; gatus presence condition owns it)" 'btrfs_scrub_stale\{mount="root"\}' invert
              expect "root last_completed ABSENT" 'btrfs_scrub_last_completed_seconds\{mount="root"\}' invert
              rm -f "$FIX/fixtures/root.fails"

              echo "=== Run E: no deferral ledger -> deferred_total 0, last_deferred 0 ==="
              write_fixture root.txt finished-fresh
              write_fixture data.txt finished-fresh
              run_collector
              expect "deferred_total=0 (absent ledger)" 'btrfs_scrub_deferred_total 0$'
              expect "last_deferred=0 (absent ledger)" 'btrfs_scrub_last_deferred_seconds 0$'

              echo "=== Run F: ledger present -> count + last-defer epoch emitted ==="
              NOW_EPOCH=$(date +%s)
              printf '%s /\n%s /data\n%s /\n' "$((NOW_EPOCH - 7200))" "$((NOW_EPOCH - 3600))" "$((NOW_EPOCH - 86400))" > "$FIX/state-root/scrub-deferrals.log"
              run_collector
              expect "deferred_total=3" 'btrfs_scrub_deferred_total 3$'
              expect "last_deferred = newest epoch" "btrfs_scrub_last_deferred_seconds $((NOW_EPOCH - 3600))\$"

              echo "=== Run G: garbage ledger values -> 0 (not a poisoned metric) ==="
              printf 'garbage line\n\n' > "$FIX/state-root/scrub-deferrals.log"
              run_collector
              expect "deferred_total still numeric garbage-safe" 'btrfs_scrub_deferred_total [0-9]+$'
              expect "last_deferred garbage-safe" 'btrfs_scrub_last_deferred_seconds [0-9]+$'
              rm -f "$FIX/state-root/scrub-deferrals.log"

              # ── Recorded-cause legs for the incomplete composite (2026-11-30,
              # freeze #67: a crash-cut scrub paged "silently wedged" for a
              # week). The boot epoch comes from the redirected /proc/stat ──
              NOW_EPOCH=$(date +%s)
              echo "=== Run H: root interrupted BEFORE this boot, no ledger ==="
              printf 'cpu  1 1\nbtime %s\n' "$((NOW_EPOCH - 3600))" > "$FIX/proc-stat"
              write_fixture root.txt interrupted
              write_fixture data.txt finished-fresh
              run_collector
              expect "crash-cut root scrub is EXPLAINED by the boot" 'btrfs_scrub_incomplete_unexplained 0$'

              echo "=== Run I: root interrupted AFTER the boot, no ledger, no churn window ==="
              printf 'cpu  1 1\nbtime %s\n' "$((NOW_EPOCH - 7200))" > "$FIX/proc-stat"
              write_fixture root.txt interrupted-now
              run_collector
              expect "interrupted after boot with no record stays UNEXPLAINED (wedge)" 'btrfs_scrub_incomplete_unexplained 1$'
              expect "root status gauge untouched (3)" 'btrfs_scrub_status\{mount="/"\} 3$'

              echo "=== Run J: same wedge, ledger entry for ANOTHER mount only ==="
              printf '%s /data\n' "$((NOW_EPOCH - 600))" > "$FIX/state-root/scrub-deferrals.log"
              run_collector
              expect "another mount's deferral does not explain this mount" 'btrfs_scrub_incomplete_unexplained 1$'

              echo "=== Run K: same wedge, scrub-guard deferral of THIS mount after the scrub began ==="
              printf '%s /data\n%s /\n' "$((NOW_EPOCH - 600))" "$((NOW_EPOCH - 300))" > "$FIX/state-root/scrub-deferrals.log"
              run_collector
              expect "a policy deferral of the mount logged after the start EXPLAINS it" 'btrfs_scrub_incomplete_unexplained 0$'

              echo "=== Run L: boot explanation OLDER than the 10-day budget ==="
              rm -f "$FIX/state-root/scrub-deferrals.log"
              printf 'cpu  1 1\nbtime %s\n' "$((NOW_EPOCH - 864001))" > "$FIX/proc-stat"
              write_fixture root.txt interrupted-old
              run_collector
              expect "a boot older than the budget no longer explains it" 'btrfs_scrub_incomplete_unexplained 1$'

              echo "=== Run M: deferral record for this mount after the start but OLDER than the budget ==="
              printf 'cpu  1 1\nbtime 0\n' > "$FIX/proc-stat"
              printf '%s /\n' "$((NOW_EPOCH - 864001))" > "$FIX/state-root/scrub-deferrals.log"
              run_collector
              expect "a deferral older than the budget no longer explains it" 'btrfs_scrub_incomplete_unexplained 1$'

              echo "=== Run N: guard churn window open -> the existing leg still explains it ==="
              rm -f "$FIX/state-root/scrub-deferrals.log"
              printf 'cpu  1 1\nbtime %s\n' "$((NOW_EPOCH - 7200))" > "$FIX/proc-stat"
              write_fixture root.txt interrupted-now
              printf '%s\nbtrfs-scrub@-.service\n' "$NOW_EPOCH" > "$FIX/churn-stopped"
              run_collector
              expect "deferred_by_guard 1" 'btrfs_scrub_deferred_by_guard 1$'
              expect "guard churn window explains the interruption" 'btrfs_scrub_incomplete_unexplained 0$'
              rm -f "$FIX/churn-stopped"

              echo "=== Mutation negative: budget neutered in a COPY must flip the explained leg ==="
              printf 'cpu  1 1\nbtime %s\n' "$((NOW_EPOCH - 3600))" > "$FIX/proc-stat"
              write_fixture root.txt interrupted
              sed 's/scrub_budget_seconds=864000$/scrub_budget_seconds=0/' "$FIX/out/run.sh" > "$FIX/out/run-mut.sh"
              if [ "$(grep -c 'scrub_budget_seconds=0$' "$FIX/out/run-mut.sh")" = "1" ]; then
                echo "PASS: mutation anchor found exactly once"
              else
                echo "FAIL: mutation anchor drifted (anchored sed matched $(grep -c 'scrub_budget_seconds=0$' "$FIX/out/run-mut.sh")x)"
                FAILS=$((FAILS+1))
              fi
              chmod +x "$FIX/out/run-mut.sh"
              "$FIX/out/run-mut.sh" >"$FIX/out/mut.log" 2>&1 || true
              expect "neutered budget fails the explained leg (fixture is not vacuous)" 'btrfs_scrub_incomplete_unexplained 1$'
              echo "=== Control: comment-only copy behaves like the real collector ==="
              sed 's/recorded causes/recorded causesX/' "$FIX/out/run.sh" > "$FIX/out/run-ctl.sh"
              chmod +x "$FIX/out/run-ctl.sh"
              "$FIX/out/run-ctl.sh" >"$FIX/out/ctl.log" 2>&1 || true
              expect "control: comment-only copy still explains the crash-cut scrub" 'btrfs_scrub_incomplete_unexplained 0$'

              if [ "$FAILS" -gt 0 ]; then
                echo "FAIL: $FAILS assertion(s) failed; last btrfs.prom:"
                cat "$FIX/textfile/btrfs.prom" || true
                echo "--- collector stderr (last run):"
                cat "$FIX/out/run.err" || true
                echo "--- all scrub lines in prom:"
                grep -n "scrub" "$FIX/textfile/btrfs.prom" || true
                echo "--- rendered staleness block:"
                grep -n "scrub_label\|scrub_started_raw\|scrub_stale_v" "$FIX/out/run.sh" | head -20
                echo "--- stub ground truth:"
                head -3 "$FIX/fixtures/root.txt" || true
                "$FIX/bin/btrfs" scrub status / > "$FIX/stub.out" 2>"$FIX/stub.err"; echo "stub rc=$?"
                head -3 "$FIX/stub.out"; cat "$FIX/stub.err"
                echo "--- run.sh PATH line:"
                grep -n "^export PATH" "$FIX/out/run.sh" | cut -c1-120
                exit 1
              fi
              echo "OK: all scrub-staleness fixture assertions passed"
              touch $out
            '';

        # Behavioral fixture for scripts/discordsync-restore-drill.sh
        # (2026-10-13 storage row: automate the weekly restore-drill).
        # REAL sqlite3 + gzip, no stubs: the script only reads dumps and
        # writes into $TMPDIR, so every fixture dump is built by
        # importing rows through the real CLI (the production dump is a
        # gzipped BINARY sqlite db, and the fixture mirrors that). Covers:
        # happy path on the NEWEST of two dumps (old=1 msg, new=3: proves
        # the sort pick), torn-gz die, valid-gz-but-not-sqlite die,
        # 0-byte newest die, no-dump die, stale-message freshness fail
        # (1h budget vs 3h-old rows), missing-table fail, empty-table
        # fail, and post-run scratch cleanup in TMPDIR.
        discordsync-restore-drill-fixture =
          pkgs.runCommand "discordsync-restore-drill-fixture"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gzip
                sqlite
              ];
            }
            ''
              set -euo pipefail
              FIX=$(mktemp -d)
              export TMPDIR="$FIX/tmp"; mkdir -p "$TMPDIR"
              DUMPS="$FIX/dumps"; mkdir -p "$DUMPS"
              export DRILL_DUMP_DIR="$DUMPS"
              FRESH="strftime('%Y-%m-%d %H:%M:%S','now')"
              STALE="strftime('%Y-%m-%d %H:%M:%S','now','-3 hours')"

              mkdb() {
                db="$1"; ts="$2"; m="$3"; e="$4"; a="$5"
                sqlite3 "$db" "CREATE TABLE messages (id TEXT PRIMARY KEY, content TEXT, created_at DATETIME);
                  CREATE TABLE events (id TEXT PRIMARY KEY, kind TEXT, created_at DATETIME);
                  CREATE TABLE attachments (id TEXT PRIMARY KEY, message_id TEXT, created_at DATETIME);"
                i=0; while [ "$i" -lt "$m" ]; do sqlite3 "$db" "INSERT INTO messages VALUES ('m$i', 'c$i', $ts);"; i=$((i + 1)); done
                i=0; while [ "$i" -lt "$e" ]; do sqlite3 "$db" "INSERT INTO events VALUES ('e$i', 'k$i', $ts);"; i=$((i + 1)); done
                i=0; while [ "$i" -lt "$a" ]; do sqlite3 "$db" "INSERT INTO attachments VALUES ('a$i', 'm0', $ts);"; i=$((i + 1)); done
              }
              mkgz() { gzip -c "$1" > "$DUMPS/$2"; }

              DRILL="$FIX/drill.sh"
              cp ${root}/scripts/discordsync-restore-drill.sh "$DRILL"
              chmod +x "$DRILL"

              rc=0; capt=""
              run() { capt=$(bash "$DRILL" 2>&1) && rc=0 || rc=$?; }
              need_rc() { [ "$rc" = "$2" ] || { echo "FAIL $1: rc=$rc want $2"; printf '%s\n' "$capt"; exit 1; }; }
              need_has() { printf '%s\n' "$capt" | grep -qF -- "$2" || { echo "FAIL $1: missing text: $2"; printf '%s\n' "$capt"; exit 1; }; }

              echo "=== Case 1: happy path, newest of two dumps wins"
              mkdb "$FIX/old.db" "$FRESH" 1 1 1; mkgz "$FIX/old.db" discordsync-db-2026-01-01.sql.gz
              mkdb "$FIX/new.db" "$FRESH" 3 4 2; mkgz "$FIX/new.db" discordsync-db-2026-06-01.sql.gz
              run; need_rc happy 0
              need_has happy "count[messages] = 3"
              need_has happy "count[events] = 4"
              need_has happy "count[attachments] = 2"
              need_has happy "drill: OK"
              [ -z "$(ls -A "$TMPDIR")" ] || { echo "FAIL happy: scratch leftovers in TMPDIR"; ls -A "$TMPDIR"; exit 1; }

              echo "=== Case 2: newest dump torn (truncated gz)"
              sz=$(stat -c %s "$DUMPS/discordsync-db-2026-06-01.sql.gz")
              head -c $((sz / 2)) "$DUMPS/discordsync-db-2026-06-01.sql.gz" > "$FIX/torn.gz"
              mv "$FIX/torn.gz" "$DUMPS/discordsync-db-2026-06-01.sql.gz"
              run; need_rc torn 1; need_has torn "gunzip"

              echo "=== Case 3: newest dump valid gz but not a sqlite db"
              rm "$DUMPS/discordsync-db-2026-06-01.sql.gz"
              printf 'definitely not a database' | gzip -c > "$DUMPS/discordsync-db-2026-07-01.sql.gz"
              run; need_rc notsqlite 1; need_has notsqlite "integrity_check"

              echo "=== Case 4: newest dump 0 bytes"
              rm "$DUMPS/discordsync-db-2026-07-01.sql.gz"
              : > "$DUMPS/discordsync-db-2026-08-01.sql.gz"
              run; need_rc zerobyte 1; need_has zerobyte "0 bytes"

              echo "=== Case 5: no dumps at all"
              rm -f "$DUMPS"/*
              run; need_rc nodump 1; need_has nodump "no discordsync-db"

              echo "=== Case 6: stale newest messages vs a 1h budget"
              mkdb "$FIX/stale.db" "$STALE" 2 2 2; mkgz "$FIX/stale.db" discordsync-db-2026-09-01.sql.gz
              export DRILL_MAX_MESSAGE_AGE_HOURS=1
              run
              unset DRILL_MAX_MESSAGE_AGE_HOURS
              need_rc stale 1
              need_has stale "newest message age"
              need_has stale "FAILED"

              echo "=== Case 7: missing attachments table (fresh timestamps)"
              sqlite3 "$FIX/miss.db" "CREATE TABLE messages (id TEXT PRIMARY KEY, content TEXT, created_at DATETIME);
                CREATE TABLE events (id TEXT PRIMARY KEY, kind TEXT, created_at DATETIME);
                INSERT INTO messages VALUES ('m0', 'c0', $FRESH);
                INSERT INTO events VALUES ('e0', 'k0', $FRESH);"
              mkgz "$FIX/miss.db" discordsync-db-2026-10-01.sql.gz
              run; need_rc missing 1; need_has missing "attachments"

              echo "=== Case 8: empty messages table"
              sqlite3 "$FIX/empty.db" "CREATE TABLE messages (id TEXT PRIMARY KEY, content TEXT, created_at DATETIME);
                CREATE TABLE events (id TEXT PRIMARY KEY, kind TEXT, created_at DATETIME);
                CREATE TABLE attachments (id TEXT PRIMARY KEY, message_id TEXT, created_at DATETIME);
                INSERT INTO events VALUES ('e0', 'k0', $FRESH);
                INSERT INTO attachments VALUES ('a0', 'm0', $FRESH);"
              mkgz "$FIX/empty.db" discordsync-db-2026-11-01.sql.gz
              run; need_rc empty 1; need_has empty "EMPTY"

              echo "discordsync-restore-drill-fixture: PASS (8 cases)"
              touch $out
            '';

      };
    };
}
