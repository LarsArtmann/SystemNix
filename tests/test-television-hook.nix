# Pure-eval test for services.television-hook (the boot hook of the owner's
# television compared with the running generation and re-applied from evo-x2,
# modules/nixos/services/television-hook.nix and pkgs/television). No VM
# boot: assertions over the resolved config of minimal hosts built with
# lib.nixosSystem (the pattern of tests/test-television-dashboard.nix), then
# one build that runs the unit's script against a fake of the apply script.
#
#   1. Enabled: a oneshot unit whose command is the compare script, heard
#      when it fails, a timer of ten minutes under the tree's hardening.
#   2. The script names the generation's apply script and the host, and takes
#      the key from the credentials of the unit: no path under /home reaches
#      the unit (it runs under a user of its own; the real start of the unit
#      is tests/test-television-hook-vm.nix).
#   3. Disabled: no unit, no timer.
#   4. The options reach the timer and the credentials.
#   5. The build: the hook of the generation keeps the interpreter of the
#      television (its first line is #!/bin/sh and it names no store path),
#      puts the authority into the database of the set's browser and mounts
#      no copy of the system store (its words are pinned; the writes are
#      read in tests/test-television-hook-vm.nix), and the script passes a
#      set that carries the generation, leaves a set that does not answer
#      alone, applies one that differs once, fails when that apply fails,
#      and refuses to run without its credentials.
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;

  hook =
    # The module reads the hardware-identity input (the hwid CLI of the set), so it gets the flake's inputs here.
    (import ../modules/nixos/services/television-hook.nix { inherit inputs; })
    .flake.nixosModules.television-hook;

  dnsLocal = import ../platforms/common/dns-local.nix;

  # The same derivation the module builds (same file, same arguments).
  pkg = pkgs.callPackage ../pkgs/television.nix {
    src = ../pkgs/television;
    television = dnsLocal.hostRecords.television;
    localNetworkModule = ../platforms/nixos/system/local-network.nix;
  };

  base = [
    { system.stateVersion = "26.11"; }
    hook
  ];

  evalConfig =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = base ++ extra;
    }).config;

  enabled = evalConfig [ { services.television-hook.enable = true; } ];
  disabled = evalConfig [ ];
  other = evalConfig [
    {
      services.television-hook = {
        enable = true;
        interval = "7min";
        host = "10.9.8.7";
        sshIdentity = "/run/keys/another";
      };
    }
  ];

  unit = enabled.systemd.services.television-hook;
  timer = enabled.systemd.timers.television-hook;
  sc = unit.serviceConfig;
  execStart = lib.removePrefix "@" sc.ExecStart;
  script = builtins.readFile execStart;

  otherScript = builtins.readFile (
    lib.removePrefix "@" other.systemd.services.television-hook.serviceConfig.ExecStart
  );

  host = dnsLocal.hostRecords.television;

  cases = [
    {
      name = "enabled-unit-exists";
      msg = "systemd.services.television-hook must exist when the module is enabled";
      ok = enabled.systemd.services ? television-hook;
    }
    {
      name = "oneshot-with-the-script";
      msg = "the unit must be a oneshot that starts the compare script, got ${
        lib.generators.toPretty { } {
          type = sc.Type or null;
          execStart = builtins.unsafeDiscardStringContext execStart;
        }
      }";
      ok =
        (sc.Type or null) == "oneshot"
        && lib.hasSuffix "/bin/television-hook-compare" (builtins.unsafeDiscardStringContext execStart);
    }
    {
      name = "timer-every-ten-minutes";
      msg = "the timer must be wanted by timers.target and fire ten minutes after each run, got ${
        lib.generators.toPretty { } {
          wantedBy = timer.wantedBy or [ ];
          interval = timer.timerConfig.OnUnitActiveSec or null;
          boot = timer.timerConfig.OnBootSec or null;
        }
      }";
      ok =
        (timer.wantedBy or [ ]) == [ "timers.target" ]
        && (timer.timerConfig.OnUnitActiveSec or null) == "10min"
        && (timer.timerConfig.OnBootSec or null) == "5min";
    }
    {
      name = "failure-is-heard";
      msg = "a failed run must reach the alert route (OnFailure)";
      ok = builtins.length (unit.onFailure or [ ]) > 0;
    }
    {
      name = "under-the-hardening";
      msg = "the unit must run under the tree's hardening, got ${
        lib.generators.toPretty { } {
          noNewPrivileges = sc.NoNewPrivileges or null;
          protectHome = sc.ProtectHome or null;
          protectSystem = sc.ProtectSystem or null;
          memoryMax = sc.MemoryMax or null;
          restart = sc.Restart or null;
        }
      }";
      ok =
        (sc.NoNewPrivileges or null) == true
        && (sc.ProtectHome or null) == true
        && (sc.ProtectSystem or null) == "strict"
        && (sc.MemoryMax or "") == "256M"
        && (sc.Restart or "no") == "no";
    }
    {
      name = "the-key-is-a-credential-of-a-user-of-its-own";
      msg = "the unit must run under a dynamic user and load the two halves of the key as credentials, got ${
        lib.generators.toPretty { } {
          dynamicUser = sc.DynamicUser or null;
          loadCredential = sc.LoadCredential or null;
          capabilityBoundingSet = sc.CapabilityBoundingSet or null;
          user = sc.User or null;
        }
      }";
      ok =
        (sc.DynamicUser or null) == true
        &&
          (sc.LoadCredential or [ ]) == [
            "ssh_key:/home/lars/.ssh/id_ed25519"
            "ssh_key.pub:/home/lars/.ssh/id_ed25519.pub"
          ]
        # No capability at all: harden names the empty set as an empty string.
        && (sc.CapabilityBoundingSet or "kept") == ""
        && !(sc ? User);
    }
    {
      name = "no-key-path-on-the-command-line";
      msg = "the command line must be the script alone, and the script must name no path under /home";
      ok =
        builtins.match ".*/home/.*" (builtins.unsafeDiscardStringContext execStart) == null
        && !lib.hasInfix "/home/" script;
    }
    {
      name = "script-names-the-generation-and-the-set";
      msg = "the script must call television-apply --check with the host and the credential, and know its line for a set that is off";
      ok =
        lib.hasInfix "television-apply" script
        && lib.hasInfix "--check" script
        && lib.hasInfix ''--host "${host}"'' script
        && lib.hasInfix ''--identity "$CREDENTIALS_DIRECTORY/ssh_key"'' script
        && lib.hasInfix "no SSH answer from" script;
    }
    {
      name = "disabled-no-unit-no-timer";
      msg = "the unit and the timer must not exist when the module is disabled";
      ok = !(disabled.systemd.services ? television-hook) && !(disabled.systemd.timers ? television-hook);
    }
    {
      name = "options-reach-timer-credentials-and-script";
      msg = "interval = 7min, host = 10.9.8.7 and the key must reach the timer, the credentials and the script";
      ok =
        (other.systemd.timers.television-hook.timerConfig.OnUnitActiveSec or null) == "7min"
        && lib.hasInfix ''--host "10.9.8.7"'' otherScript
        &&
          (other.systemd.services.television-hook.serviceConfig.LoadCredential or [ ]) == [
            "ssh_key:/run/keys/another"
            "ssh_key.pub:/run/keys/another.pub"
          ];
    }
    {
      name = "branches-distinct";
      msg = "the enabled and disabled hosts must resolve to different configurations";
      ok = enabled.systemd.services ? television-hook && !(disabled.systemd.services ? television-hook);
    }
  ];

  failed = builtins.filter (case: !case.ok) cases;
  okLines = lib.concatStringsSep "\n" (map (case: "OK   ${case.name}") cases) + "\n";
  report =
    "television-hook eval test FAILED: ${toString (builtins.length failed)} of"
    + " ${toString (builtins.length cases)} cases\n"
    + lib.concatMapStrings (case: "FAIL ${case.name}: ${case.msg}\n") failed;
in
if failed == [ ] then
  pkgs.runCommand "television-hook-eval-test"
    {
      nativeBuildInputs = [ pkg ];
      inherit okLines;
      script = execStart;
      passAsFile = [
        "okLines"
        "script"
      ];
    }
    ''
      cat "$okLinesPath"
      compare="$(cat "$scriptPath")"

      # The hook of the generation keeps the interpreter the television has.
      hook="${pkg}/share/television/50-systemnix"
      head -n 1 "$hook" > "$TMPDIR/first"
      grep -qx '#!/bin/sh' "$TMPDIR/first" || {
        echo "the hook's first line is not #!/bin/sh: $(cat "$TMPDIR/first")" >&2
        exit 1
      }
      if grep -q '/nix/store' "$hook"; then
        echo "the hook names a store path, and none exists on the television" >&2
        exit 1
      fi

      # Where the browser of the set decides: its own NSS database. The hook that mounted a copy of the system store
      # over /etc/ssl/certs (2026-12-18 to 2026-12-22) passed every line of this test and changed nothing for the
      # browser, so the words are pinned here and the writes themselves are read in tests/test-television-hook-vm.nix.
      needs() {
        grep -qF -- "$1" "$hook" || {
          echo "the hook no longer carries: $1" >&2
          exit 1
        }
      }
      needs 'NSSDB=/mnt/lg/cache/webbrowser/chrome/nssdb'
      needs 'certutil -A -d "sql:$NSSDB" -n dnsblockd-CA -t '
      needs "-t 'C,,' -i \"\$CA\""
      if grep -qF 'mount --bind' "$hook" || [ "$(grep -cF 'systemnix-certs' "$hook")" != 1 ]; then
        echo "the hook mounts a copy of the system store again, and the browser of the set does not read it" >&2
        exit 1
      fi

      # The fake of the apply script: it records every call and answers as the leg needs.
      mkdir -p "$TMPDIR/fake/bin"
      cat > "$TMPDIR/fake/bin/television-apply" <<'FAKE'
      #!/bin/sh
      printf '%s\n' "$*" >> "$CALLS"
      if [ "$1" = --check ]; then
        case "$FAKE_MODE" in
          same) echo "ok    hook abc"; exit 0 ;;
          off) echo "television-apply: no SSH answer from 192.168.1.10"; exit 1 ;;
          differs | differs-fail) echo "DIFF  hook television: old, tree: new"; exit 1 ;;
        esac
      fi
      if [ "$FAKE_MODE" = differs-fail ]; then
        echo "television-apply: a write failed"
        exit 1
      fi
      echo "television-apply: applied"
      FAKE
      chmod 755 "$TMPDIR/fake/bin/television-apply"

      # The credentials of the unit, as systemd hands them to the script.
      mkdir -p "$TMPDIR/credentials"
      : > "$TMPDIR/credentials/ssh_key"
      : > "$TMPDIR/credentials/ssh_key.pub"

      run() {
        # run <mode>: one run of the unit's script with the fake in place.
        : > "$TMPDIR/calls"
        status=0
        CREDENTIALS_DIRECTORY="$TMPDIR/credentials" TELEVISION_APPLY="$TMPDIR/fake/bin/television-apply" CALLS="$TMPDIR/calls" FAKE_MODE="$1" "$compare" > "$TMPDIR/out" 2>&1 || status=$?
      }
      expected="--check --host ${host} --identity $TMPDIR/credentials/ssh_key"

      # A set that carries the generation: one read, a pass.
      run same
      test "$status" = 0
      test "$(cat "$TMPDIR/calls")" = "$expected"
      grep -q "carries what this generation carries" "$TMPDIR/out"

      # A set that does not answer: one read, no apply, no failure.
      run off
      test "$status" = 0
      test "$(cat "$TMPDIR/calls")" = "$expected"
      grep -q "does not answer" "$TMPDIR/out"

      # A set that differs: the read, then one apply without --check.
      run differs
      test "$status" = 0
      test "$(cat "$TMPDIR/calls")" = "$expected
      --host ${host} --identity $TMPDIR/credentials/ssh_key"
      grep -q "applying it" "$TMPDIR/out"

      # An apply that fails fails the unit.
      run differs-fail
      test "$status" = 1
      test "$(wc -l < "$TMPDIR/calls")" = 2
      grep -q "a write failed" "$TMPDIR/out"

      # Without the credentials of the unit the script refuses and calls nothing.
      : > "$TMPDIR/calls"
      status=0
      TELEVISION_APPLY="$TMPDIR/fake/bin/television-apply" CALLS="$TMPDIR/calls" FAKE_MODE=same env -u CREDENTIALS_DIRECTORY "$compare" > "$TMPDIR/out" 2>&1 || status=$?
      test "$status" != 0
      test ! -s "$TMPDIR/calls"
      grep -q "carries no credentials" "$TMPDIR/out"

      echo "television-hook eval test: all cases OK, the script's five legs run against the fake"
      touch $out
    ''
else
  pkgs.runCommand "television-hook-eval-test"
    {
      inherit report;
      passAsFile = [ "report" ];
    }
    ''
      cat "$reportPath"
      exit 1
    ''
