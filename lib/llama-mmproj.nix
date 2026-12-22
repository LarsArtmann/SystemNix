# The multimodal projector of a llama.cpp model (llama-server's `--mmproj`).
#
# Owner directive 2026-12-21: "--mmproj is always added for all llama models
# that support it". A model supports it when a projector GGUF sits beside it.
# Every module that starts a llama.cpp server goes through this file
# (llama-chat, llama-vlm, kaby), so the rule holds by construction instead
# of by a path typed per model.
#
# llama.cpp does not look there on its own: `--mmproj-auto` (on by default)
# finds a projector only for a model loaded from a Hugging Face repo. Measured
# on the pinned build (v1.1.1) with a weightless scratch router on 2026-12-21:
# a preset section that names no projector lists `input_modalities ["text"]`
# while `mmproj-Qwen4-35B-A3B-F16.gguf` sits in the model's own directory, and
# the section with `mmproj = <file>` hands the child `--mmproj <file>` and
# lists `["text","image"]`. So the file is found and named HERE.
#
# It is found where the model tree is, at the unit's start, not at
# evaluation: a pure evaluation sees nothing under /data (`readDir` is
# refused there, and `pathExists` answers false for a path outside the
# store: `builtins.pathExists "/tmp"` read false pure and true impure on
# nix 2.35.6, 2026-12-22), and a projector's name is not to guess
# (`mmproj.gguf`,
# `mmproj-Qwen4-35B-A3B-F16.gguf`). Two scripts do it:
#
#   bin/llama-mmproj-exec   <auto|require|off> <model> <projector or -> -- <command…>
#       runs a single-model server with the projector beside its model
#       (`bin` below);
#   presetStart             the ExecStartPre of a router unit: it copies the
#       preset this configuration rendered (a TEMPLATE: it carries only the
#     projectors named as paths) and adds `mmproj = <file>` to the section of
#       every model that has one.
#
# Both source libexec/llama-mmproj.sh. scripts/lib/llama-chat-catalogue.sh
# carries the same finder for the post-deploy battery; both are pinned on
# tests/fixtures/llama-mmproj (checks.x86_64-linux.llama-mmproj-selftest and
# llama-chat-catalogue-selftest).
#
# Why it fails where it does: a child whose `--mmproj` file is missing or
# unloadable exits non-zero (tools/server/server-context.cpp, load_model, at
# v1.1.1) instead of serving text-only, so a projector that is named and not
# on disk takes every request for that model down. A named projector that is
# not there, two beside one model, or a model that REQUIRES one and has none
# (mmproj = true) fail the unit's start with the reason, never the first
# request.
lib:
let
  inherit (lib)
    concatMapStringsSep
    escapeShellArg
    hasPrefix
    isString
    optional
    optionalString
    ;
  inherit (builtins)
    dirOf
    match
    pathExists
    ;

  # One value for every module's `mmproj` option.
  type = lib.types.nullOr (
    lib.types.oneOf [
      lib.types.bool
      lib.types.str
    ]
  );

  # option <default> <subject>: the declaration, named `mmproj` in every
  # module.
  option =
    default: subject:
    lib.mkOption {
      inherit type default;
      description = ''
        The multimodal projector of ${subject}: the file llama-server
        mounts with `--mmproj` so the model reads images
        (lib/llama-mmproj.nix). It is looked for beside the model at every
        start of the unit: a regular file named with "mmproj" that ends in
        ".gguf" and starts with the GGUF magic (the first shard of a split
        one). A model without one is served text-only.
        null: mounted when the model has one.
        true: the same, and the unit fails to start while the model has
        none: the capability is required.
        "path": this projector, wherever it lives (another quant's
        directory); the unit fails to start while it is not there.
        false: none, even beside the model.
      '';
    };

  # The three words a start script takes for one model.
  mode =
    setting:
    if setting == false then
      "off"
    else if setting == true then
      "require"
    else
      "auto";
  explicit = setting: if isString setting then setting else "-";
  # A projector named as a path is the template preset's to carry: the start
  # script checks it and adds nothing.
  line = setting: optionalString (isString setting) "mmproj = ${setting}\n";

  # One word of a unit's command line: a path systemd would not split.
  isOneWord = path: match "[^[:space:]\"'\\\\]*" path != null;

  # assertions <option path> <model path> <setting>: what an evaluation can
  # see of a wrong setting, as a failed assertion: a relative path and a
  # path that would not survive a command line, always; a file that is not
  # there only for a model inside the store (pure evaluation answers
  # pathExists for store paths alone, so the tests' fixtures are checked
  # here and a model under /data is checked at the unit's start instead).
  assertions =
    optionPath: modelPath: setting:
    let
      wrong =
        if !isString setting then
          null
        else if !hasPrefix "/" setting then
          ''"${setting}" is not an absolute path: the start script resolves a relative one against the unit's working directory, not the model tree.''
        else if !isOneWord setting then
          ''"${setting}" holds whitespace or a quote, and a unit's command line would split it.''
        else if pathExists (dirOf modelPath) && !pathExists setting then
          ''"${setting}" does not exist, and a model whose projector is missing fails every request: restore the file, name another one, or set the option to false.''
        else
          null;
    in
    optional (wrong != null) {
      assertion = false;
      message = "${optionPath}: ${wrong}";
    };

  # bin { pkgs }: the derivation with bin/llama-mmproj-exec and
  # libexec/llama-mmproj.sh.
  bin =
    { pkgs }:
    let
      mmprojLib = pkgs.writeText "llama-mmproj.sh" ''
        # shellcheck shell=bash
        # The projector of a llama.cpp model, found on the machine that runs
        # it. Sourced by bin/llama-mmproj-exec and by the preset start script
        # of a router unit (lib/llama-mmproj.nix). Requires errexit and
        # nounset from the sourcing script.
        #
        # mmproj_find <model directory>
        #   The projectors beside a model, one per line, sorted: regular files
        #   (or links to one) named with "mmproj", ending in ".gguf" and
        #   starting with the GGUF magic, the first shard of a split projector
        #   only (llama-server takes the first, as of a split model). Nothing
        #   when there is none. A file so named that is no GGUF is reported
        #   and skipped.
        mmproj_find() {
          local dir=$1 file
          [ -d "$dir" ] || return 0
          while IFS= read -r file; do
            if [ "$(head -c 4 -- "$file" 2>/dev/null)" != "GGUF" ]; then
              echo "llama-mmproj: ignoring $file: not a GGUF file (its first four bytes are not the GGUF magic)" >&2
              continue
            fi
            printf '%s\n' "$file"
          done < <(find "$dir" -maxdepth 1 \( -type f -o -xtype f \) -iname '*mmproj*.gguf' \
            \( ! -name '*-of-*' -o -name '*-00001-of-*' -o -name '*-1-of-*' \) | LC_ALL=C sort)
        }

        # mmproj_resolve <mode> <model> <explicit>
        #   mode: auto, require or off. explicit: a projector path, or "-" for
        #   none. Prints the projector to mount, nothing for a text-only
        #   model. Returns 1 with the reason on stderr when the configuration
        #   is wrong: an explicit file that is not there, more than one
        #   projector beside the model, or a required one that is missing.
        mmproj_resolve() {
          local mode=$1 model=$2 explicit=$3 found count
          [ "$mode" != off ] || return 0
          if [ "$explicit" != - ]; then
            if [ ! -r "$explicit" ]; then
              echo "llama-mmproj: $explicit does not exist, and a model whose projector is missing fails every request: restore the file, name another one, or set the option to false" >&2
              return 1
            fi
            printf '%s\n' "$explicit"
            return 0
          fi
          found="$(mmproj_find "$(dirname -- "$model")")"
          count="$(printf '%s' "$found" | grep -c . || true)"
          if [ "$count" -gt 1 ]; then
            echo "llama-mmproj: more than one projector sits beside $model ($(printf '%s' "$found" | tr '\n' ' ')): name the one to mount with the option's path value" >&2
            return 1
          fi
          if [ "$count" -eq 1 ]; then
            printf '%s\n' "$found"
            return 0
          fi
          if [ "$mode" = require ]; then
            echo "llama-mmproj: $model requires a projector (mmproj = true) and none sits beside it: restore the file, name one with the option's path value, or set the option to false" >&2
            return 1
          fi
        }

        # mmproj_preset_add <preset file> <model id> <model> <mode> <explicit>
        #   Adds `mmproj = <file>` to the model's section of a llama.cpp
        #   router preset when the model has a projector and the section names
        #   none. The file is rewritten in place.
        # shellcheck disable=SC2329  # invoked by the preset start script that sources this file
        mmproj_preset_add() {
          local preset=$1 id=$2 model=$3 mode=$4 explicit=$5 projector
          projector="$(mmproj_resolve "$mode" "$model" "$explicit")" || return 1
          [ -n "$projector" ] || return 0
          grep -qx -F "[$id]" "$preset" || {
            echo "llama-mmproj: the preset has no section [$id] for $model" >&2
            return 1
          }
          projector=''${projector//\\/\\\\}
          awk -v section="[$id]" -v line="mmproj = $projector" '
            /^\[.*\][[:space:]]*$/ {
              if (inside && !have) print line
              inside = ($0 == section)
              have = !inside
              print
              next
            }
            inside && $1 == "mmproj" { have = 1 }
            { print }
            END { if (inside && !have) print line }
          ' "$preset" > "$preset.new"
          mv -- "$preset.new" "$preset"
        }
      '';
      mmprojExec = pkgs.writeShellApplication {
        name = "llama-mmproj-exec";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.findutils
          pkgs.gnugrep
        ];
        text = ''
          # llama-mmproj-exec <auto|require|off> <model> <projector or -> -- <command…>
          #   Runs a single-model llama.cpp server with the projector beside
          #   its model: the command gets `--mmproj <file>` when the model has
          #   one. lib/llama-mmproj.nix.
          if [ "$#" -lt 5 ] || [ "''${4:-}" != -- ]; then
            echo "usage: llama-mmproj-exec <auto|require|off> <model> <projector or -> -- <command...>" >&2
            exit 2
          fi
          # The library is checked on its own in the derivation that ships it.
          # shellcheck source=/dev/null
          source ${mmprojLib}
          projector="$(mmproj_resolve "$1" "$2" "$3")"
          shift 4
          if [ -n "$projector" ]; then
            set -- "$@" --mmproj "$projector"
          fi
          exec "$@"
        '';
      };
    in
    pkgs.runCommand "llama-mmproj" { nativeBuildInputs = [ pkgs.shellcheck ]; } ''
      install -Dm 0644 ${mmprojLib} $out/libexec/llama-mmproj.sh
      # A link, not a copy: the script is a wrapper whose program sits beside it.
      mkdir -p $out/bin
      ln -s ${lib.getExe mmprojExec} $out/bin/llama-mmproj-exec
      # The library is sourced, so writeShellApplication never checks it.
      shellcheck -s bash $out/libexec/llama-mmproj.sh
    '';

  # execStart <bin> <setting> <model> <command>: the ExecStart of a
  # single-model server.
  execStart =
    mmprojBin: setting: model: command:
    "${lib.getExe' mmprojBin "llama-mmproj-exec"} ${mode setting} ${model} ${explicit setting} -- ${command}";

  # presetStart pkgs <name> <template> <models>: the ExecStartPre script of a
  # router unit. <models> is a list of { id, model, setting }; it takes the
  # path of the preset to write (the unit's runtime directory) and copies the
  # template there with each model's projector added.
  presetStart =
    pkgs: name: template: models:
    pkgs.writeShellApplication {
      name = "llama-mmproj-preset-${name}";
      runtimeInputs = [
        pkgs.coreutils
        pkgs.findutils
        pkgs.gawk
        pkgs.gnugrep
      ];
      text = ''
        # Writes the preset a llama.cpp router loads: the template this
        # configuration rendered, with `mmproj = <file>` added to the section
        # of every model that has a projector beside it (lib/llama-mmproj.nix).
        # usage: $0 <output file>
        out=''${1:?usage: llama-mmproj-preset-${name} <output file>}
        # The library is checked on its own in the derivation that ships it.
        # shellcheck source=/dev/null
        source ${bin { inherit pkgs; }}/libexec/llama-mmproj.sh
        work=$(mktemp)
        trap 'rm -f -- "$work" "$work.new"' EXIT
        cp -- ${template} "$work"
        ${concatMapStringsSep "\n" (
          m:
          "mmproj_preset_add \"$work\" ${escapeShellArg m.id} ${escapeShellArg m.model} ${mode m.setting} ${escapeShellArg (explicit m.setting)}"
        ) models}
        install -Dm 0644 -- "$work" "$out"
      '';
    };
in
{
  inherit
    assertions
    bin
    execStart
    line
    option
    presetStart
    type
    ;
}
