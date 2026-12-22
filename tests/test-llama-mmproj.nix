# The projector of a llama.cpp model, on real files (lib/llama-mmproj.nix).
#
# Owner directive 2026-12-21: "--mmproj is always added for all llama models
# that support it". A model supports it when a projector GGUF sits beside it,
# and llama.cpp does not look there: `--mmproj-auto` serves a Hugging Face
# download only (common/download.cpp at v1.1.1), and on the pinned build a
# preset section that names no projector lists `input_modalities ["text"]`
# while the file sits in the model's own directory (weightless scratch
# router, 2026-12-21). So the unit names it. The directory cannot be read at
# evaluation (a pure evaluation sees nothing outside the store: no directory,
# and `pathExists` answers false for a path there, so the fixtures of this
# test live in the source tree), which is why two STORE scripts look at every
# start:
#
#   llama-mmproj-exec              the ExecStart of every single-model server;
#   llama-mmproj-preset-llama-chat
#                                  the ExecStartPre of the chat router: it
#                                  writes the preset the router loads, the
#                                  template with `mmproj = <file>` per model.
#
# This check RUNS both on tests/fixtures/llama-mmproj, whose directories pin
# one shape of a model tree each (the README there lists them). A child whose
# projector is missing or unloadable exits non-zero instead of serving
# text-only (tools/server/server-context.cpp, load_model, at v1.1.1), so
# every wrong configuration must fail the start with its reason: the
# negative half. scripts/test-llama-chat-catalogue.sh pins the battery's
# finder on the same fixtures.
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;
  mmprojLib = (import ../lib/default.nix lib).llamaMmproj;
  mmprojBin = mmprojLib.bin { inherit pkgs; };
  fixtures = ./fixtures/llama-mmproj;
  fx = sub: "${fixtures}/${sub}";

  llamaChatModule =
    (import ../modules/nixos/services/llama-chat.nix { }).flake.nixosModules.llama-chat;
  # Co-import: the module declares a services.integration entry.
  integrationModule =
    (import ../modules/nixos/services/integration.nix { }).flake.nixosModules.integration;
  primaryUserStub = {
    options.users.primaryUser = lib.mkOption { type = lib.types.str; };
    config.users.primaryUser = "lars";
  };
  # Same minimal system as tests/test-llama-chat-accelerator.nix.
  eval =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = [
        llamaChatModule
        integrationModule
        primaryUserStub
        {
          nixpkgs.pkgs = pkgs.extend (
            _final: prev: {
              psi-wait-gate = prev.runCommand "psi-wait-gate-stub" { meta.mainProgram = "psi-wait-gate"; } ''
                mkdir -p $out/bin
                touch $out/bin/psi-wait-gate
              '';
            }
          );
        }
        {
          system.stateVersion = "26.11";
          services.llama-chat.enable = true;
        }
        extra
      ];
    }).config;

  qwenLike = fx "qwen-like/model-00001-of-00002.gguf";
  # The primary model requires its projector (mmproj = true) and has one;
  # one catalogue model per shape of directory.
  router = eval {
    services.llama-chat.modelPath = qwenLike;
    services.llama-chat.router.models = {
      plain.path = fx "plain/model.gguf";
      off = {
        path = fx "jan/model.gguf";
        mmproj = false;
      };
      explicit = {
        path = fx "split/model.gguf";
        mmproj = fx "jan/mmproj.gguf";
      };
      linked.path = fx "symlink/model.gguf";
      dir.path = fx "dir/model.gguf";
      fake.path = fx "not-gguf/model.gguf";
    };
  };
  routerTwo = eval {
    services.llama-chat.modelPath = qwenLike;
    services.llama-chat.router.models.two.path = fx "two/model.gguf";
  };
  routerWithout = eval { services.llama-chat.modelPath = fx "plain/model.gguf"; };
  routerGone = eval {
    services.llama-chat.modelPath = qwenLike;
    services.llama-chat.router.models.gone = {
      path = fx "plain/model.gguf";
      mmproj = fx "nope.gguf";
    };
  };
  routerPresetKey = eval {
    services.llama-chat.modelPath = qwenLike;
    services.llama-chat.router.models.keyed = {
      path = fx "plain/model.gguf";
      preset.mmproj = fx "jan/mmproj.gguf";
    };
  };
  single = eval {
    services.llama-chat.router.enable = false;
    services.llama-chat.modelPath = qwenLike;
  };
  singleOff = eval {
    services.llama-chat.router.enable = false;
    services.llama-chat.modelPath = qwenLike;
    services.llama-chat.mmproj = false;
  };
  singlePath = eval {
    services.llama-chat.router.enable = false;
    services.llama-chat.modelPath = qwenLike;
    services.llama-chat.mmproj = fx "jan/mmproj.gguf";
  };

  unit = c: c.systemd.services.llama-chat;
  preStart = c: (unit c).serviceConfig.ExecStartPre;
  execStart = c: (unit c).serviceConfig.ExecStart;
  failed = c: map (a: a.message) (builtins.filter (a: !a.assertion) c.assertions);
  # lib.hasInfix goes through builtins.match, which takes no string that
  # carries a store context: a needle or a line that names a fixture file is
  # compared without it.
  hasInfix =
    needle: line:
    lib.hasInfix (builtins.unsafeDiscardStringContext needle) (
      builtins.unsafeDiscardStringContext line
    );
  refusedWith = c: words: builtins.any (m: builtins.all (w: lib.hasInfix w m) words) (failed c);

  cases = [
    {
      name = "the brain requires its projector by default (mmproj = true)";
      pass = router.services.llama-chat.mmproj == true;
    }
    {
      name = "a catalogue model is text-only without a projector by default (mmproj = null)";
      pass = router.services.llama-chat.router.models.plain.mmproj == null;
    }
    {
      name = "router: the router loads the preset ExecStartPre writes, not the store template";
      pass =
        lib.hasInfix "--models-preset /run/llama-chat/models.ini " (execStart router)
        && lib.hasSuffix "/bin/llama-mmproj-preset-llama-chat /run/llama-chat/models.ini" (preStart router);
    }
    {
      name = "router: a runtime directory holds that preset";
      pass = (unit router).serviceConfig.RuntimeDirectory == "llama-chat";
    }
    {
      name = "router: the single-model psi gate is not rendered";
      pass = !(lib.hasInfix "psi-wait-gate" (preStart router));
    }
    {
      name = "router: a projector named as a relative path is not caught by an assertion";
      pass = refusedWith (eval { services.llama-chat.mmproj = "mmproj.gguf"; }) [
        "not an absolute path"
      ];
    }
    {
      name = "router: a projector path with whitespace is not caught by an assertion";
      pass = refusedWith (eval { services.llama-chat.mmproj = "/a b/mmproj.gguf"; }) [
        "holds whitespace"
      ];
    }
    {
      name = "router: a projector path that is not there is not caught by an assertion";
      pass = refusedWith routerGone [ "does not exist" ];
    }
    {
      name = "router: a mmproj key in a raw preset is not refused";
      pass = refusedWith routerPresetKey [ "must not carry a mmproj key" ];
    }
    {
      name = "router: a projector flag in extraArgs is not refused";
      pass =
        refusedWith (eval { services.llama-chat.extraArgs = [ "--no-mmproj" ]; }) [
          "must not carry a projector flag"
        ]
        && refusedWith (eval { services.llama-chat.extraArgs = [ "--mmproj=/x/mmproj.gguf" ]; }) [
          "must not carry a projector flag"
        ];
    }
    {
      name = "single: ExecStart runs the server through llama-mmproj-exec in require mode";
      pass = lib.hasPrefix "${lib.getExe' mmprojBin "llama-mmproj-exec"} require ${qwenLike} - -- " (
        execStart single
      );
    }
    {
      name = "single: mmproj = false renders off";
      pass = hasInfix "/llama-mmproj-exec off ${qwenLike} - -- " (execStart singleOff);
    }
    {
      name = "single: a projector named as a path is the wrapper's argument";
      # A path is checked by the wrapper whatever the mode word says.
      pass = hasInfix "/llama-mmproj-exec auto ${qwenLike} ${fx "jan/mmproj.gguf"} -- " (
        execStart singlePath
      );
    }
    {
      name = "single: the psi-wait-gate stays";
      pass = lib.hasInfix "psi-wait-gate" (preStart single);
    }
    {
      name = "single: the runtime directory is the router's alone";
      pass = (unit single).serviceConfig.RuntimeDirectory or "" == "";
    }
  ];
  broken = map (c: c.name) (builtins.filter (c: !c.pass) cases);

  # ---- the single-model wrapper on the fixtures -------------------------
  execCheck = pkgs.runCommand "llama-mmproj-exec-selftest" { } ''
    fail() { echo "llama-mmproj exec selftest FAILED: $1"; exit 1; }
    exec_=${lib.getExe' mmprojBin "llama-mmproj-exec"}
    printer=${pkgs.coreutils}/bin/printf
    tmp=$(mktemp -d)
    # server_args <mode> <model> <explicit>: the words the server would be
    # started with, one per line; nothing when the start is refused.
    server_args() { "$exec_" "$1" "$2" "$3" -- "$printer" '%s\n' server: >"$tmp/args" 2>"$tmp/err"; }
    expect() { # <label> <lines...>
      local label=$1
      shift
      : >"$tmp/want"
      [ $# -eq 0 ] || "$printer" '%s\n' "$@" >"$tmp/want"
      diff -u "$tmp/want" "$tmp/args" || fail "$label: the server's arguments differ"
    }
    refused() { # <label> <rc> <reason>
      [ "$2" -eq 1 ] || fail "$1: exit $2, wanted 1"
      [ -s "$tmp/args" ] && fail "$1: a refused start still started a server"
      grep -qF -- "$3" "$tmp/err" || fail "$1: the reason lacks '$3'"
    }
    fx=${fixtures}

    rc=0; server_args auto "$fx/qwen-like/model-00001-of-00002.gguf" - || rc=$?
    [ "$rc" -eq 0 ] || fail "auto beside a named projector: exit $rc"
    expect "auto beside a named projector" server: --mmproj "$fx/qwen-like/mmproj-Model-F16.gguf"
    rc=0; server_args require "$fx/qwen-like/model-00001-of-00002.gguf" - || rc=$?
    [ "$rc" -eq 0 ] || fail "require beside a named projector: exit $rc"
    expect "require beside a named projector" server: --mmproj "$fx/qwen-like/mmproj-Model-F16.gguf"
    rc=0; server_args off "$fx/qwen-like/model-00001-of-00002.gguf" - || rc=$?
    [ "$rc" -eq 0 ] || fail "off beside a projector: exit $rc"
    expect "off beside a projector" server:
    rc=0; server_args auto "$fx/split/model.gguf" - || rc=$?
    [ "$rc" -eq 0 ] || fail "a split projector: exit $rc"
    expect "the first shard of a split projector" server: --mmproj "$fx/split/mmproj-00001-of-00002.gguf"
    rc=0; server_args auto "$fx/jan/model.gguf" - || rc=$?
    [ "$rc" -eq 0 ] || fail "the Jan layout: exit $rc"
    expect "the Jan layout" server: --mmproj "$fx/jan/mmproj.gguf"
    rc=0; server_args auto "$fx/symlink/model.gguf" - || rc=$?
    [ "$rc" -eq 0 ] || fail "a link to a projector: exit $rc"
    expect "a link to a projector" server: --mmproj "$fx/symlink/mmproj.gguf"
    rc=0; server_args auto "$fx/plain/model.gguf" - || rc=$?
    [ "$rc" -eq 0 ] || fail "no projector: exit $rc"
    expect "no projector" server:
    rc=0; server_args auto "$fx/dir/model.gguf" - || rc=$?
    [ "$rc" -eq 0 ] || fail "a directory named like a projector: exit $rc"
    expect "a directory named like a projector" server:
    grep -qF "not a GGUF file" "$tmp/err" && fail "a directory was read as a file"
    rc=0; server_args auto "$fx/not-gguf/model.gguf" - || rc=$?
    [ "$rc" -eq 0 ] || fail "a file that is no GGUF: exit $rc"
    expect "a file named like a projector that is no GGUF" server:
    grep -qF "not a GGUF file" "$tmp/err" || fail "a file that is no GGUF was skipped silently"
    rc=0; server_args auto "$fx/plain/model.gguf" "$fx/jan/mmproj.gguf" || rc=$?
    [ "$rc" -eq 0 ] || fail "a projector named as a path: exit $rc"
    expect "a projector named as a path" server: --mmproj "$fx/jan/mmproj.gguf"
    rc=0; server_args auto "$fx/nonexistent/model.gguf" - || rc=$?
    [ "$rc" -eq 0 ] || fail "auto where the model directory is absent: exit $rc"
    expect "auto where the model directory is absent" server:

    rc=0; server_args require "$fx/plain/model.gguf" - || rc=$?
    refused "require without a projector" "$rc" "requires a projector"
    rc=0; server_args require "$fx/nonexistent/model.gguf" - || rc=$?
    refused "require where the model directory is absent" "$rc" "requires a projector"
    rc=0; server_args auto "$fx/two/model.gguf" - || rc=$?
    refused "two projectors" "$rc" "more than one projector"
    grep -qF "$fx/two/mmproj-f16.gguf" "$tmp/err" || fail "the ambiguity does not name the files"
    grep -qF "$fx/two/mmproj-q8_0.gguf" "$tmp/err" || fail "the ambiguity does not name the second file"
    rc=0; server_args auto "$fx/plain/model.gguf" "$fx/jan/nope.gguf" || rc=$?
    refused "a projector that is not there" "$rc" "does not exist"
    rc=0; server_args off "$fx/plain/model.gguf" "$fx/jan/nope.gguf" || rc=$?
    [ "$rc" -eq 0 ] || fail "off with a projector path that is not there: exit $rc (off mounts nothing, so nothing is required of the path)"
    expect "off with a projector path that is not there" server:
    rc=0; "$exec_" auto "$fx/plain/model.gguf" || rc=$?
    [ "$rc" -eq 2 ] || fail "a command line without --: exit $rc, wanted 2"
    touch $out
  '';

  # ---- the router's ExecStartPre on the fixtures ------------------------
  # One `section | mmproj line` pair per section that ends with one. A
  # projector named as a path is the template's and stays exactly once; off
  # stays empty beside a projector; a link is followed; a directory and a
  # file that is no GGUF add nothing. The written preset is the template plus
  # those lines and nothing else.
  presetCheck =
    pkgs.runCommand "llama-mmproj-preset-selftest"
      {
        passAsFile = [
          "routerStart"
          "routerTwoStart"
          "routerWithoutStart"
          "want"
        ];
        routerStart = preStart router;
        routerTwoStart = preStart routerTwo;
        routerWithoutStart = preStart routerWithout;
        # Sections come in the template's order, which is by name.
        want =
          lib.concatStringsSep "\n" [
            "[explicit] mmproj = ${fx "jan/mmproj.gguf"}"
            "[linked] mmproj = ${fx "symlink/mmproj.gguf"}"
            "[qwen4-35b-a3b-uncensored] mmproj = ${fx "qwen-like/mmproj-Model-F16.gguf"}"
          ]
          + "\n";
      }
      ''
        fail() { echo "llama-mmproj preset selftest FAILED: $1"; exit 1; }
        tmp=$(mktemp -d)
        script=$(cut -d' ' -f1 "$routerStartPath")
        template=$(sed -n 's/^cp -- \([^ ]*\) "\$work"$/\1/p' "$script")
        [ -n "$template" ] && [ -r "$template" ] || fail "the start script names no readable template"

        # The template carries the projector named as a path, and only that one.
        n=$(grep -c '^mmproj = ' "$template" || true)
        [ "$n" -eq 1 ] || fail "the template carries $n projector lines, wanted the one named as a path"
        grep -qF 'mmproj = ${fx "jan/mmproj.gguf"}' "$template" || fail "the template lost the projector named as a path"

        rc=0; "$script" "$tmp/models.ini" 2>"$tmp/err" || rc=$?
        [ "$rc" -eq 0 ] || fail "the start script exited $rc: $(head -3 "$tmp/err")"
        awk '/^\[/{s=$0} /^mmproj = /{print s" "$0}' "$tmp/models.ini" >"$tmp/got"
        diff -u "$wantPath" "$tmp/got" || fail "the projector lines of the written preset differ"
        added=$(diff "$template" "$tmp/models.ini" | grep -c '^>' || true)
        [ "$added" -eq 2 ] || fail "the written preset differs from the template in $added lines, wanted 2 added (the primary model's and the linked one's)"
        diff "$template" "$tmp/models.ini" | grep -q '^<' && fail "the written preset dropped a line of the template"
        n=$(grep -c '^mmproj = ' "$tmp/models.ini" || true)
        [ "$n" -eq 3 ] || fail "the written preset carries $n projector lines, wanted 3 (the primary model, the one named as a path, the linked one)"
        grep -qF 'mmproj = ${fx "jan/mmproj.gguf"}' "$tmp/models.ini" || fail "the written preset lost the projector named as a path"

        rc=0; "$(cut -d' ' -f1 "$routerTwoStartPath")" "$tmp/two.ini" 2>"$tmp/err" || rc=$?
        [ "$rc" -eq 1 ] || fail "two projectors beside a catalogue model: the start script exited $rc, wanted 1"
        grep -qF "more than one projector" "$tmp/err" || fail "two projectors: the reason is not named"
        rc=0; "$(cut -d' ' -f1 "$routerWithoutStartPath")" "$tmp/without.ini" 2>"$tmp/err" || rc=$?
        [ "$rc" -eq 1 ] || fail "a brain without its projector: the start script exited $rc, wanted 1"
        grep -qF "requires a projector" "$tmp/err" || fail "a brain without its projector: the reason is not named"
        touch $out
      '';
in
if broken == [ ] then
  pkgs.runCommand "llama-mmproj-selftest" { } ''
    # Naming the two checks makes them inputs of this build; `:` keeps their
    # store paths from being executed as commands.
    : ${execCheck} ${presetCheck}
    touch $out
  ''
else
  pkgs.runCommand "llama-mmproj-selftest" { } ''
    echo "llama-mmproj selftest FAILED for: ${lib.concatStringsSep ", " broken}"
    exit 1
  ''
