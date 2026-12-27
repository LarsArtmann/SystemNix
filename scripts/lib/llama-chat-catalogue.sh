# llama-chat assertions (2026-12-06, 2026-12-13) — sourced by
# scripts/post-deploy-check.sh and pinned by
# scripts/test-llama-chat-catalogue.sh (flake check
# llama-chat-catalogue-selftest), so every verdict leg is fixture-proven
# instead of proven once on a live deploy.
#
# Why the deploy can assert the catalogue at all: llama.cpp router mode answers
# /v1/models in milliseconds without mapping a single weight (measured 2026-12-06:
# router start 1.5 s, RSS ~220 MB, every model `unloaded`), so a post-deploy
# probe touches no GGUF. The contract is asserted in three halves:
#   (1) every preset section the RUNNING unit names appears in the listing —
#       the ids are read from the preset file the unit's own ExecStart names
#       (the one its ExecStartPre writes at start; the store template stands
#       in while the unit is not running), so a hardcoded id list cannot pass
#       while the unit serves something else;
#   (2) the preset pins `load-on-startup = false` — a boot that maps 23.4 GB
#       is the freeze #40/#43 seed. A model that is loaded AT THE PROBE is a
#       WARN, not a FAIL (2026-12-16): the router loads on demand and keeps
#       a model for its idle TTL, so every real request inside that window
#       made the old leg fail (6 of the deploys of 2026-12-14..16); the unit's
#       own start contract is what forbids a LOADED start.
#   (3) a model with a projector beside its file is listed with the "image"
#       input modality (2026-12-21, owner directive: a model with a projector
#       is always mounted with it, lib/llama-mmproj.nix). The router computes
#       that array from the projector file it was given
#       (tools/server/server-models.cpp, mtmd_get_cap_from_file, at v1.1.1),
#       so the listing says what the unit mounts and nothing loads for it; a
#       model listed text-only beside a projector is one the unit started
#       without it.
#
# The second assertion (2026-12-13) reads no endpoint: every crush model
# record that declares reasoning levels over a preset model must name levels
# the brain's chat template accepts. The template lives in the GGUF, so the
# list in services.llama-chat.reasoningEfforts and the literal pins in the
# tests are a copy of it: a brain swap or a template change that moves the
# levels turns every thinking request at such a level into an HTTP 400, with
# nothing red at eval.
#
# Requires from the sourcing script: PORT_LLAMA_CHAT (integration manifest;
# catalogue), CRUSH_RC (the deployed crushrc; thinking levels), and
# report_pass/report_fail/report_skip/report_warn, plus
# systemctl/curl/jq/find/head/dirname/sed/grep/tr/sort on PATH.
# shellcheck shell=bash disable=SC2034  # sourced, never executed

# llama_mmproj_find <model directory>
#   The projectors beside a llama.cpp model, one per line, sorted: the files
#   the unit mounts at its start (lib/llama-mmproj.nix, libexec/llama-mmproj.sh,
#   mmproj_find): regular files or links to one, named with "mmproj", ending
#   in ".gguf" and starting with the GGUF magic, the first shard of a split
#   one. Nothing when there is none. Kept to the same rule as the unit's
#   finder: scripts/test-llama-chat-catalogue.sh pins both on
#   tests/fixtures/llama-mmproj.
llama_mmproj_find() {
  local dir=$1 file
  [ -d "$dir" ] || return 0
  while IFS= read -r file; do
    [ "$(head -c 4 -- "$file" 2>/dev/null)" = "GGUF" ] || continue
    printf '%s\n' "$file"
  done < <(find "$dir" -maxdepth 1 \( -type f -o -xtype f \) -iname '*mmproj*.gguf' \
    \( ! -name '*-of-*' -o -name '*-00001-of-*' -o -name '*-1-of-*' \) | LC_ALL=C sort)
}

# llama_mmproj_blind <listing>
#   The models a llama.cpp router lists WITHOUT the "image" input modality
#   while a projector sits beside the file their own `--model` argument
#   names, one id per line. Prints nothing when there are none. Reads three
#   commands; an unreadable listing reads as none, so the caller reports
#   whether jq ran at all.
llama_mmproj_blind() {
  local id model projectors
  while IFS=$'\t' read -r id model; do
    [ -n "$id" ] || continue
    projectors="$(llama_mmproj_find "$(dirname -- "$model")" | head -1)"
    [ -n "$projectors" ] || continue
    printf '%s\n' "$id"
  done < <(printf '%s' "$1" | jq -r '
    .data[]?
    | select(((.architecture.input_modalities // []) | index("image")) == null)
    | ((.status.args // []) | index("--model")) as $i
    | select($i != null)
    | "\(.id)\t\(.status.args[$i + 1])"' 2>/dev/null)
}

check_llama_chat_catalogue() {
  if ! systemctl list-unit-files 'llama-chat*' --no-legend 2>/dev/null | grep -q llama-chat; then
    report_skip "llama-chat router - unit absent from systemd"
    return 0
  fi
  if [ -z "${PORT_LLAMA_CHAT:-}" ]; then
    report_skip "llama-chat router - port unresolvable (integration manifest absent or drifted)"
    return 0
  fi

  local preset ids total listing missing id preload pinned loaded
  # ExecStart renders as `{ path=… ; argv[]=… ; … }`, so the arg value ends at
  # the next space or `;` — hence the excluded characters in the class.
  preset="$(systemctl show llama-chat -p ExecStart --value 2>/dev/null |
    sed -n 's/.*--models-preset \([^; ][^; ]*\).*/\1/p' | head -1)"
  if [ -n "$preset" ] && [ ! -r "$preset" ]; then
    # The unit is not running, so its runtime directory is gone: the store
    # TEMPLATE its ExecStartPre copies stands in for the ids (the projector
    # lines that script adds are read from the listing, not from the file).
    local pre
    pre="$(systemctl show llama-chat -p ExecStartPre --value 2>/dev/null |
      sed -n 's/.*path=\([^ ;]*\).*/\1/p' | head -1)"
    preset="$(sed -n 's/^cp -- \([^ ]*\) "\$work"$/\1/p' "$pre" 2>/dev/null | head -1 || true)"
  fi
  if [ -z "$preset" ] || [ ! -r "$preset" ]; then
    report_skip "llama-chat router - unit is not in router mode (no readable --models-preset in its ExecStart)"
    return 0
  fi

  ids="$(sed -n 's/^\[\([^]]*\)\]$/\1/p' "$preset" | grep -v '^\*$' || true)"
  total="$(printf '%s\n' "$ids" | grep -c . || true)"
  if [ "$total" -eq 0 ]; then
    report_fail "llama-chat router - the preset the unit names has no model sections (generated INI empty: services.llama-chat.{modelPath,alias} unmet?)"
    return 0
  fi

  # The catalogue is the ROUTER's answer, and the router listens on the private
  # backend port of its `--port` argument, behind the public socket of the
  # manifest port. Every NEW connection to the public socket first passes the
  # psi-wait-gate, which holds it in 30 s steps while io PSI is at 30 % or
  # more (150 s measured on 2026-12-27 under an IO storm, against 15 s + 60 s
  # here), so a probe of the manifest port measures the gate, not the router;
  # the backend answers in about a millisecond whatever the pressure. Without
  # `--port` in the ExecStart (a single-port shape) the manifest port is the
  # listener.
  local port
  port="$(systemctl show llama-chat -p ExecStart --value 2>/dev/null |
    sed -n 's/.*--port \([0-9]\{1,5\}\).*/\1/p' | head -1)"
  port="${port:-$PORT_LLAMA_CHAT}"
  listing="$(curl -s --max-time 15 "http://127.0.0.1:${port}/v1/models" 2>/dev/null || true)"
  if [ -z "$listing" ]; then
    sleep 20
    listing="$(curl -s --max-time 60 "http://127.0.0.1:${port}/v1/models" 2>/dev/null || true)"
  fi
  if [ -z "$listing" ]; then
    report_fail "llama-chat router - /v1/models unreachable on the router's port ${port} (read from --port in ExecStart, the manifest port when absent; 15 s and 80 s probes; journalctl -u llama-chat -n 30)"
    return 0
  fi

  # Dots in an id are regex-escaped; the separator is spaced-lenient because
  # llama.cpp's JSON is compact today and a serializer change must not read as
  # a missing model. The listing is a few KB, so the pipes stay far below the
  # SIGPIPE window that makes `producer | grep -q` lie under pipefail.
  missing=""
  while IFS= read -r id; do
    [ -n "$id" ] || continue
    if ! printf '%s' "$listing" | grep -qE "\"id\"[[:space:]]*:[[:space:]]*\"${id//./\\.}\""; then
      missing="$missing $id"
    fi
  done <<<"$ids"

  # The start contract, read from the preset the unit names: a `true` in ANY
  # section (the [*] block or a per-model override) makes the router map
  # weights at start, and a [*] block without the pin says the same by
  # omission. Every command whose failure is a verdict is guarded (errexit).
  preload="$(grep -i -E '^[[:space:]]*load-on-startup[[:space:]]*=[[:space:]]*(true|1|yes|on)[[:space:]]*$' "$preset" 2>/dev/null | head -1 || true)"
  if sed -n '/^\[\*\]$/,/^$/p' "$preset" 2>/dev/null | grep -q -x -F 'load-on-startup = false'; then
    pinned=1
  else
    pinned=0
  fi

  # The projector of each model (header, third half). Only models listed
  # text-only are looked at, through the file their own arguments name. jq
  # is the reader: without it nothing was judged, and the verdict says so.
  local blind with_images have_jq=1
  blind="$(llama_mmproj_blind "$listing" | tr '\n' ' ')"
  blind="${blind% }"
  command -v jq >/dev/null 2>&1 || have_jq=0
  with_images="$(printf '%s' "$listing" |
    jq -r '[.data[]? | select(((.architecture.input_modalities // []) | index("image")) != null)] | length' 2>/dev/null || true)"

  if [ -n "$missing" ]; then
    report_fail "llama-chat router - preset model(s) absent from /v1/models:$missing"
  elif [ -n "${blind// /}" ]; then
    report_fail "llama-chat router - model(s) listed text-only beside a projector: $blind (the unit started without mounting it: its ExecStartPre's lines in journalctl -u llama-chat -n 30; lib/llama-mmproj.nix)"
  elif [ -n "$preload" ]; then
    report_fail "llama-chat router - the preset asks for a load at start ($preload): the router must start weightless"
  elif [ "$pinned" -ne 1 ]; then
    report_fail "llama-chat router - the [*] section no longer pins load-on-startup = false: the router must start weightless"
  elif printf '%s' "$listing" | grep -qE '"value"[[:space:]]*:[[:space:]]*"loaded"'; then
    # One line per model object (GNU sed reads \n in the replacement), so the
    # id and the status stay together; a spaced serializer falls back to "one".
    loaded="$(printf '%s' "$listing" | sed 's/{"id"/\n{"id"/g' | grep -E '"value"[[:space:]]*:[[:space:]]*\"loaded"' | sed -n 's/^{"id":"\([^"]*\)".*/\1/p' | tr '\n' ' ' || true)"
    report_warn "llama-chat router - preset model(s) LOADED at the probe (${loaded:-one}): a request loaded it on demand and the idle TTL keeps it; load-on-startup = false is pinned in the preset, so nothing loaded at start"
  elif [ "$have_jq" -ne 1 ]; then
    report_warn "llama-chat router - /v1/models lists all ${total} preset model(s), none loaded; the preset pins load-on-startup = false; NO jq on PATH, so the projector of no model was checked"
  else
    report_pass "llama-chat router - /v1/models lists all ${total} preset model(s), none loaded; the preset pins load-on-startup = false; ${with_images:-0} listed with images, none text-only beside a projector"
  fi
}

# How a chat template states its reasoning levels. Qwen4's template tests
# membership in a tuple that also holds the `off` sentinel; a template may
# instead compare the variable against literals. Both forms are read.
LLAMA_CHAT_EFFORT_DECL_RE="reasoning_effort (not )?in ?\\([^)]*\\)|reasoning_effort *(==|!=) *['\"][A-Za-z_]+['\"]"

# llama_chat_template_levels <template-file>
# The effort levels a chat template declares, one per line, sorted. The file
# is the GGUF itself (the template is a metadata string ahead of the tensor
# data, so a prefix read touches no weight: 10.9 MB into the 28 GB Qwen4
# shard, 2026-12-13) or a chat-template-file. Returns 2 when the file cannot
# be read and 1 when no declaration is inside the prefix: a GGUF keeps its
# metadata before the tensors but not always before the tokenizer arrays, so
# the prefix starts at LLAMA_CHAT_TEMPLATE_HEAD_BYTES and doubles up to
# LLAMA_CHAT_TEMPLATE_MAX_BYTES. `off` and `none` are the template's words for
# "no reasoning", not levels.
llama_chat_template_levels() {
  local file=$1
  local size=${LLAMA_CHAT_TEMPLATE_HEAD_BYTES:-33554432}
  local max=${LLAMA_CHAT_TEMPLATE_MAX_BYTES:-536870912}
  local decl levels
  [ -r "$file" ] || return 2
  while :; do
    decl="$(head -c "$size" -- "$file" 2>/dev/null |
      LC_ALL=C grep -a -o -E "$LLAMA_CHAT_EFFORT_DECL_RE" 2>/dev/null | sort -u || true)"
    [ -n "$decl" ] && break
    [ "$size" -ge "$max" ] && return 1
    size=$((size * 2))
  done
  levels="$(printf '%s\n' "$decl" |
    LC_ALL=C grep -o -E "['\"][A-Za-z_]+['\"]" | tr -d "'\"" |
    LC_ALL=C grep -v -x -E 'off|none' | sort -u || true)"
  [ -n "$levels" ] || return 1
  printf '%s\n' "$levels"
}

# llama_chat_preset_model <preset> <alias>
# The file that carries the brain's chat template: the section's
# chat-template-file when it names one, else its model (the GGUF's own
# template). Prints nothing when the alias has neither.
llama_chat_preset_model() {
  local preset=$1 alias=$2 esc section file c
  esc=$alias
  for c in '\' '.' '[' ']' '*' '^' '$'; do
    esc=${esc//"$c"/\\$c}
  done
  section="$(sed -n "/^\[$esc\]\$/,/^\$/p" "$preset" 2>/dev/null || true)"
  [ -n "$section" ] || return 1
  file="$(printf '%s\n' "$section" | sed -n 's/^chat-template-file = //p' | head -1)"
  [ -n "$file" ] || file="$(printf '%s\n' "$section" | sed -n 's/^model = //p' | head -1)"
  [ -n "$file" ] || return 1
  printf '%s\n' "$file"
}

# llama_chat_rc_reasoning_records <crushrc> <preset>
# Every crush model record that declares reasoning levels over a model the
# preset serves: "<alias>|<levels, comma-separated>|<default effort or empty>"
# per line. A record over an id the preset does not serve is another
# provider's model and is not this check's.
llama_chat_rc_reasoning_records() {
  local rcfile=$1 preset=$2 line rest id alias levels default toks i
  while IFS= read -r line; do
    case "$line" in
    *'model add '*) ;;
    *) continue ;;
    esac
    case "$line" in
    *'--reasoning-level '*) ;;
    *) continue ;;
    esac
    rest="$(printf '%s' "$line" | sed -E 's/"[^"]*"//g; s/^[[:space:]]*//')"
    read -r -a toks <<<"$rest"
    [ "${toks[0]:-}" = model ] && [ "${toks[1]:-}" = add ] || continue
    id="${toks[2]:-}"
    alias="${id#*/}"
    [ -n "$alias" ] && [ "$alias" != "$id" ] || continue
    grep -qx -F "[$alias]" "$preset" 2>/dev/null || continue
    levels="" default=""
    for ((i = 3; i < ${#toks[@]}; i++)); do
      case "${toks[i]}" in
      --reasoning-level)
        levels="${levels:+$levels,}${toks[i + 1]:-}"
        i=$((i + 1))
        ;;
      --reasoning-effort)
        default="${toks[i + 1]:-}"
        i=$((i + 1))
        ;;
      esac
    done
    [ -n "$levels" ] || continue
    printf '%s|%s|%s\n' "$alias" "$levels" "$default"
  done <"$rcfile"
}

# Every command whose failure is a VERDICT, not an abort, is guarded: the
# battery runs under errexit, so an unguarded `$(...)` that returns 1 would end
# the whole battery instead of printing its FAIL line.
check_llama_chat_thinking_levels() {
  if [ -z "${CRUSH_RC:-}" ] || [ ! -r "${CRUSH_RC:-}" ]; then
    report_skip "llama-chat thinking levels - no crushrc to read (programs.crush-config not enabled)"
    return 0
  fi
  if ! systemctl list-unit-files 'llama-chat*' --no-legend 2>/dev/null | grep -q llama-chat; then
    report_skip "llama-chat thinking levels - unit absent from systemd"
    return 0
  fi
  local preset records
  # ExecStart renders as `{ path=… ; argv[]=… ; … }`, so the arg value ends at
  # the next space or `;` — hence the excluded characters in the class.
  preset="$(systemctl show llama-chat -p ExecStart --value 2>/dev/null |
    sed -n 's/.*--models-preset \([^; ][^; ]*\).*/\1/p' | head -1 || true)"
  if [ -z "$preset" ] || [ ! -r "$preset" ]; then
    report_skip "llama-chat thinking levels - unit is not in router mode (no readable --models-preset in its ExecStart)"
    return 0
  fi
  records="$(llama_chat_rc_reasoning_records "$CRUSH_RC" "$preset" || true)"
  if [ -z "$records" ]; then
    report_skip "llama-chat thinking levels - no crush model record declares reasoning levels over a brain"
    return 0
  fi

  local alias levels default model tmpl rc bad extra l wanted
  while IFS='|' read -r alias levels default; do
    [ -n "$alias" ] || continue
    model="$(llama_chat_preset_model "$preset" "$alias" || true)"
    if [ -z "$model" ]; then
      report_fail "llama-chat thinking levels - $alias: the preset section names neither a model nor a chat-template-file"
      continue
    fi
    if [ ! -r "$model" ]; then
      report_fail "llama-chat thinking levels - $alias: template source unreadable ($model)"
      continue
    fi
    tmpl=""
    rc=0
    tmpl="$(llama_chat_template_levels "$model")" || rc=$?
    if [ "$rc" -ne 0 ] || [ -z "$tmpl" ]; then
      report_fail "llama-chat thinking levels - $alias: no effort levels readable in its chat template ($model; a template that states them another way needs the reader in scripts/lib/llama-chat-catalogue.sh extended)"
      continue
    fi
    bad=""
    read -r -a wanted <<<"${levels//,/ }"
    for l in "${wanted[@]}"; do
      printf '%s\n' "$tmpl" | grep -qx -- "$l" || bad="$bad $l"
    done
    if [ -n "$default" ] && ! printf '%s\n' "$tmpl" | grep -qx -- "$default"; then
      bad="$bad $default (the default effort)"
    fi
    if [ -n "$bad" ]; then
      report_fail "llama-chat thinking levels - $alias: the brain's chat template rejects effort level(s):$bad (a thinking request at such a level is an HTTP 400; template accepts: $(printf '%s ' $tmpl))"
      continue
    fi
    extra=""
    while IFS= read -r l; do
      [ -n "$l" ] || continue
      case ",$levels," in
      *",$l,"*) ;;
      *) extra="$extra $l" ;;
      esac
    done <<<"$tmpl"
    if [ -n "$extra" ]; then
      report_warn "llama-chat thinking levels - $alias: the brain's chat template also accepts effort level(s):$extra (the crush record does not offer them)"
    fi
    report_pass "llama-chat thinking levels - $alias: levels $(printf '%s ' $levels)and default ${default:-(none declared)} are accepted by the brain's chat template"
  done <<<"$records"
}
