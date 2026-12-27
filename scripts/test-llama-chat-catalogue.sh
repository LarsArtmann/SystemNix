#!/usr/bin/env bash
# Fixture selftest for scripts/lib/llama-chat-catalogue.sh (the post-deploy
# catalogue assertion added 2026-12-06 with llama.cpp router mode).
#
# The battery runs once per deploy, so a verdict leg that is wrong reads as a
# green or a red nobody questions. This pins every leg against fixtures:
#   1 all models listed, none loaded        → PASS
#   2 spaced/pretty JSON                    → PASS (serializer change must not
#                                             read as a missing model)
#   3 a preset model missing from the list   → FAIL naming that model
#   4 a model LOADED at the probe            → WARN (loaded on demand inside
#                                             the idle TTL; the preset pins
#                                             load-on-startup = false)
#   5 endpoint dead                          → FAIL (unreachable)
#   6 unit not in router mode                → SKIP (no --models-preset)
#   7 unit absent from systemd               → SKIP
#   8 port unresolvable (no manifest)        → SKIP
#   9 preset with no model sections          → FAIL (empty generated INI)
#  4b a per-model `load-on-startup = true`  → FAIL (weights mapped at start,
#                                             whatever the probe sees)
#  4c a [*] block without the pin           → FAIL (weightless by omission
#                                             is not a contract)
#  4d `load-on-startup = TRUE`               → FAIL (case-insensitive read)
#
# Leg 3 is the one that matters most: the assertion exists because a model id
# that never reaches /v1/models is invisible to every other check — the unit is
# healthy, /health answers, and only the consumer that names that model fails.
# Leg 1b (2026-12-21): the preset the unit names is the file its ExecStartPre
# writes under /run/llama-chat, which is gone while the unit is not running;
# the store TEMPLATE that script copies stands in for the ids then.
#
# The third battery (2026-12-21) pins the projector assertion: a model with a
# projector beside its file must be listed with the "image" input modality
# (owner directive: a model with a projector is always mounted with it). The
# unit finds the file at its start (lib/llama-mmproj.nix) and the router
# computes the modalities from the file it was given, so the listing says
# what was mounted:
#  27 the finder on the shapes the unit's finder takes (the same table as
#     tests/test-llama-mmproj.nix)                    → the counted files
#  28 a model mounted with its projector              → PASS, counting it
#  29 a model listed text-only beside a projector    → FAIL naming the model
#  30 that, in the spaced JSON form                    → FAIL (still read)
#  31 that, beside another model that is loaded      → FAIL (not the load WARN)
#  32 a file that is no GGUF beside the model        → PASS (no projector there)
#  33 a split projector's first shard beside a model → FAIL (it is one)
#  34 its second shard alone                         → PASS (none there)
#  35 a model that lists no arguments                → PASS (nothing to look at)
#  36 no jq on PATH                                  → WARN saying so
#  1b the runtime preset is gone, the template readable → PASS
#  1c neither readable                               → SKIP
#
# The second battery (2026-12-13) pins the thinking-levels assertion
# (check_llama_chat_thinking_levels): every crush model record that declares
# reasoning levels over a preset model must name levels the brain's chat
# template accepts, read from the file the preset names (a GGUF's own template
# or a chat-template-file), never from an endpoint:
#  10 record and template agree                → PASS, one verdict, no warn
#  11 a level the template rejects             → FAIL naming the level
#  12 a default effort the template rejects    → FAIL naming the default
#  13 the template accepts more than offered   → PASS plus a WARN naming them
#  14 only level-less records (and other providers' models) → SKIP
#  15 a template without effort levels         → FAIL (nothing readable)
#  16 a template that knows only `off`         → FAIL (off is not a level)
#  17 comparison-style template                → PASS
#  18 an alias with dots                       → PASS (section lookup is literal)
#  19 a chat-template-file section             → PASS (reads that file)
#  20 a section with neither model nor template file → FAIL
#  21 the declaration sits beyond the first prefix → PASS (the prefix widens)
#  22 the declaration sits beyond the maximum  → FAIL
#  23 the model file is missing                → FAIL (unreadable)
#  24 no crushrc / an unreadable crushrc       → SKIP
#  25 unit not in router mode                  → SKIP
#  26 unit absent from systemd                → SKIP
#
# The thinking harness runs under errexit, as the battery does: a FAIL verdict
# that aborted the script instead of printing reads as a crash, not a check.
#
# Usage: bash scripts/test-llama-chat-catalogue.sh
# Exit 0 only when every leg lands its expected verdict.
set -uo pipefail

LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/llama-chat-catalogue.sh"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/llama-chat-catalogue-selftest.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

pass=0
fail=0
ok() {
  pass=$((pass + 1))
  printf 'PASS: %s\n' "$*"
}
bad() {
  fail=$((fail + 1))
  printf 'FAIL: %s\n' "$*"
}

# The generated preset shape llama-chat.nix renders (ids = section names, the
# [*] block is NOT a model).
PRESET_OK="$WORK/preset.ini"
cat >"$PRESET_OK" <<'INI'
version = 1

[*]
dedup-cache-models = true
jinja = true
load-on-startup = false

[bonsai-2.5-27b-q2_0]
c = 32768
model = /data/models/llm/Ternary-Bonsai-2.5-27B-GGUF/Ternary-Bonsai-2.5-27B-Q2_0.gguf

[qwen4-35b-a3b-uncensored]
c = 204800
model = /data/models/llm/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M-00001-of-00002.gguf
INI

PRESET_EMPTY="$WORK/preset-empty.ini"
printf 'version = 1\n\n[*]\nload-on-startup = false\n' >"$PRESET_EMPTY"

LISTING_OK='{"object":"list","data":[{"id":"qwen4-35b-a3b-uncensored","status":{"value":"unloaded"}},{"id":"bonsai-2.5-27b-q2_0","status":{"value":"unloaded"}}]}'
LISTING_SPACED='{"data":[ { "id" : "qwen4-35b-a3b-uncensored", "status": { "value" : "unloaded" } }, { "id" : "bonsai-2.5-27b-q2_0" } ]}'
LISTING_MISSING='{"data":[{"id":"qwen4-35b-a3b-uncensored","status":{"value":"unloaded"}}]}'
LISTING_LOADED='{"data":[{"id":"qwen4-35b-a3b-uncensored","status":{"value":"loaded"}},{"id":"bonsai-2.5-27b-q2_0","status":{"value":"unloaded"}}]}'

# run_case <name> <expected: pass|fail|skip> <marker> <listing> <execstart> <unit-present: 0|1> <port> [execstartpre] [path] [expected-url]
#   execstartpre: what `systemctl show llama-chat -p ExecStartPre` prints (default: nothing)
#   path:         a PATH for the leg (default: this shell's)
#   expected-url: when set, the URL the probe must have asked for (the last
#                 call of the mock curl), whatever the verdict was
run_case() {
  local name="$1" expect="$2" marker="$3" listing="$4" execstart="$5" units="$6" port="$7" execpre="${8:-}" path="${9:-}" expecturl="${10:-}"
  local out
  out="$(
    bash -c '
      set -uo pipefail
      LIB="$1" LISTING="$2" EXECSTART="$3" UNITS="$4" PORT_LLAMA_CHAT="$5" WORK="$6" EXECPRE="$7"
      : > "$WORK/curl-n"
      [ -z "$8" ] || PATH="$8"
      report_pass() { printf "VERDICT=pass %s\n" "$*"; }
      report_fail() { printf "VERDICT=fail %s\n" "$*"; }
      report_skip() { printf "VERDICT=skip %s\n" "$*"; }
      report_warn() { printf "VERDICT=warn %s\n" "$*"; }
      systemctl() {
        case "$*" in
          *list-unit-files*) [ "$UNITS" = 1 ] && printf "llama-chat.service enabled\nllama-chat.socket enabled\n"; return 0 ;;
          *"show llama-chat -p ExecStartPre"*) [ -n "$EXECPRE" ] && printf "%s" "$EXECPRE"; return 0 ;;
          *"show llama-chat -p ExecStart"*) printf "%s" "$EXECSTART"; return 0 ;;
        esac
        return 0
      }
      curl() {
        local n
        n=$(( $(cat "$WORK/curl-n" 2>/dev/null || echo 0) + 1 ))
        printf '%s' "$n" > "$WORK/curl-n"
        printf '%s' "${!#}" > "$WORK/curl-url"
        case "$LISTING" in
          EMPTY_THEN:*) [ "$n" -ge 2 ] && printf "%s" "${LISTING#EMPTY_THEN:}" ;;
          *) printf "%s" "$LISTING" ;;
        esac
      }
      sleep() { :; }
      # shellcheck disable=SC1090
      source "$LIB"
      check_llama_chat_catalogue
    ' _ "$LIB" "$listing" "$execstart" "$units" "$port" "$WORK" "$execpre" "$path" 2>&1
  )"
  local got
  got="$(printf '%s\n' "$out" | sed -n 's/^VERDICT=\([a-z]*\).*/\1/p' | head -1)"
  if [ -n "$expecturl" ] && [ "$(cat "$WORK/curl-url" 2>/dev/null)" != "$expecturl" ]; then
    bad "$name: the probe asked for '$(cat "$WORK/curl-url" 2>/dev/null)', expected '$expecturl'"
    return
  fi
  if [ "$got" != "$expect" ]; then
    bad "$name: expected VERDICT=$expect, got '${got:-<none>}' — output: $(printf '%s' "$out" | tr '\n' ' ')"
    return
  fi
  if [ -n "$marker" ] && ! printf '%s' "$out" | grep -qE "$marker"; then
    bad "$name: verdict $expect but message '$marker' absent — output: $(printf '%s' "$out" | tr '\n' ' ')"
    return
  fi
  ok "$name: $expect${marker:+ ($marker)}"
}

ES_ROUTER="{ path=/nix/store/x-llama-server ; argv[]=/nix/store/x-llama-server --models-preset $PRESET_OK --models-max 1 --sleep-idle-seconds 3600 --host 127.0.0.1 --port 8851 ; ignore_errors=no ; }"
ES_ROUTER_EMPTY="{ path=/nix/store/x-llama-server ; argv[]=/nix/store/x-llama-server --models-preset $PRESET_EMPTY --models-max 1 ; }"
ES_SINGLE="{ path=/nix/store/x-llama-server ; argv[]=/nix/store/x-llama-server -m /data/model.gguf --alias qwen4-35b-a3b-uncensored ; }"

run_case "all-listed-none-loaded" pass 'lists all 2 preset model' "$LISTING_OK" "$ES_ROUTER" 1 8850
run_case "spaced-json" pass 'lists all 2 preset model' "$LISTING_SPACED" "$ES_ROUTER" 1 8850
run_case "model-missing" fail 'absent from /v1/models: bonsai-2\.5-27b-q2_0' "$LISTING_MISSING" "$ES_ROUTER" 1 8850
run_case "loaded-on-demand" warn 'LOADED at the probe \(qwen4-35b-a3b-uncensored' "$LISTING_LOADED" "$ES_ROUTER" 1 8850
run_case "endpoint-dead" fail 'unreachable on the router.s port 8851 \(read from --port in ExecStart' "" "$ES_ROUTER" 1 8850 "" "" "http://127.0.0.1:8851/v1/models"
# 2026-12-27: the public socket of the manifest port (8850) gates every new
# connection behind the psi-wait-gate (150 s under the IO storm of that
# deploy's smoke, against 15 s + 60 s here), so the probe reads the router's
# own listener. Without `--port` in the ExecStart the manifest port stands.
run_case "probes-the-backend-port-not-the-gated-socket" pass 'lists all 2 preset model' "$LISTING_OK" "$ES_ROUTER" 1 8850 "" "" "http://127.0.0.1:8851/v1/models"
run_case "single-port-shape-probes-the-manifest-port" pass 'lists all 2 preset model' "$LISTING_OK" "{ path=/nix/store/x-llama-server ; argv[]=/nix/store/x-llama-server --models-preset $PRESET_OK --models-max 1 ; }" 1 8850 "" "" "http://127.0.0.1:8850/v1/models"
run_case "endpoint-slow-then-lists" pass 'lists all 2 preset model' "EMPTY_THEN:$LISTING_OK" "$ES_ROUTER" 1 8850
run_case "not-router-mode" skip 'not in router mode' "$LISTING_OK" "$ES_SINGLE" 1 8850
run_case "unit-absent" skip 'unit absent from systemd' "$LISTING_OK" "$ES_SINGLE" 0 8850
run_case "port-unresolvable" skip 'port unresolvable' "$LISTING_OK" "$ES_ROUTER" 1 ""
run_case "empty-preset" fail 'has no model sections' "$LISTING_OK" "$ES_ROUTER_EMPTY" 1 8850

# A per-model override that asks for a load at start must FAIL even when the
# probe sees every model unloaded (the router may not have mapped it yet).
PRESET_PRELOAD="$WORK/preset-preload.ini"
cat >"$PRESET_PRELOAD" <<'INI'
version = 1

[*]
dedup-cache-models = true
load-on-startup = false

[bonsai-2.5-27b-q2_0]
model = /data/models/llm/Ternary-Bonsai-2.5-27B-GGUF/Ternary-Bonsai-2.5-27B-Q2_0.gguf
load-on-startup = true

[qwen4-35b-a3b-uncensored]
model = /data/models/llm/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M-00001-of-00002.gguf
INI
PRESET_UNPINNED="$WORK/preset-unpinned.ini"
cat >"$PRESET_UNPINNED" <<'INI'
version = 1

[*]
dedup-cache-models = true

[qwen4-35b-a3b-uncensored]
model = /data/models/llm/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M-00001-of-00002.gguf

[bonsai-2.5-27b-q2_0]
model = /data/models/llm/Ternary-Bonsai-2.5-27B-GGUF/Ternary-Bonsai-2.5-27B-Q2_0.gguf
INI
PRESET_PRELOAD_CAPS="$WORK/preset-preload-caps.ini"
sed 's/^load-on-startup = true$/load-on-startup = TRUE/' "$PRESET_PRELOAD" >"$PRESET_PRELOAD_CAPS"

es_of() { # <preset>
  printf '{ path=/nix/store/x-llama-server ; argv[]=/nix/store/x-llama-server --models-preset %s --models-max 1 ; }' "$1"
}
run_case "per-model-preload" fail 'asks for a load at start.*load-on-startup = true' "$LISTING_OK" "$(es_of "$PRESET_PRELOAD")" 1 8850
run_case "star-block-unpinned" fail "\[\*\] section no longer pins load-on-startup = false" "$LISTING_OK" "$(es_of "$PRESET_UNPINNED")" 1 8850
run_case "preload-uppercase" fail 'asks for a load at start.*load-on-startup = TRUE' "$LISTING_OK" "$(es_of "$PRESET_PRELOAD_CAPS")" 1 8850

# ---- the projector (2026-12-21) ---------------------------------------------
# Stand-ins, as tests/fixtures/llama-mmproj: a model is a few bytes starting
# with the GGUF magic, a projector the same under a name with "mmproj".
mm_dir() { # <name> <projector files...>
  local name=$1 f
  shift
  mkdir -p "$WORK/$name"
  printf 'GGUF\nmodel\n' >"$WORK/$name/model-00001-of-00002.gguf"
  for f in "$@"; do
    printf 'GGUF\nprojector\n' >"$WORK/$name/$f"
  done
}
finder_case() { # <name> <directory> <expected number of projectors>
  local got
  got="$(
    # shellcheck disable=SC1090
    source "$LIB"
    llama_mmproj_find "$2" | wc -l
  )"
  if [ "$got" -eq "$3" ]; then
    ok "finder: $1 ($3)"
  else
    bad "finder: $1: expected $3 projector(s), got $got"
  fi
}
mm_dir one mmproj-Model-F16.gguf
mm_dir plain
mm_dir two mmproj-f16.gguf mmproj-q8_0.gguf
mm_dir split mmproj-00001-of-00002.gguf mmproj-00002-of-00002.gguf
mm_dir split-tail mmproj-00002-of-00002.gguf
mm_dir fake
printf 'not a gguf\n' >"$WORK/fake/mmproj.gguf"
mm_dir dirshape
mkdir "$WORK/dirshape/mmproj.gguf"
printf 'GGUF\ninner\n' >"$WORK/dirshape/mmproj.gguf/inner.gguf"
mm_dir target
printf 'GGUF\nprojector\n' >"$WORK/target/mmproj-F16.gguf"
mm_dir linked
ln -s ../target/mmproj-F16.gguf "$WORK/linked/mmproj.gguf"

finder_case one-projector "$WORK/one" 1
finder_case no-projector "$WORK/plain" 0
finder_case two-projectors "$WORK/two" 2
finder_case split-first-shard-only "$WORK/split" 1
finder_case a-second-shard-alone "$WORK/split-tail" 0
finder_case a-file-that-is-no-gguf "$WORK/fake" 0
finder_case a-directory "$WORK/dirshape" 0
finder_case a-link-to-one "$WORK/linked" 1

# mm_entry <id> <model> <input modalities, JSON> [status] [args tail: , "--mmproj","<file>"]
mm_entry() {
  printf '{"id":"%s","status":{"value":"%s","args":["/nix/store/x-llama-server","--model","%s"%s]},"architecture":{"input_modalities":%s,"output_modalities":["text"]}}' \
    "$1" "${4:-unloaded}" "$2" "${5:-}" "$3"
}
# mm_listing <entry>...
mm_listing() {
  printf '{"object":"list","data":['
  local first=1 e
  for e in "$@"; do
    [ "$first" -eq 1 ] || printf ','
    first=0
    printf '%s' "$e"
  done
  printf ']}'
}
QWEN_ID=qwen4-35b-a3b-uncensored
BONSAI_ID=bonsai-2.5-27b-q2_0
Q="$(mm_entry "$QWEN_ID" "$WORK/one/model-00001-of-00002.gguf" '["text","image"]' unloaded ",\"--mmproj\",\"$WORK/one/mmproj-Model-F16.gguf\"")"
Q_TEXT="$(mm_entry "$QWEN_ID" "$WORK/one/model-00001-of-00002.gguf" '["text"]')"
Q_FAKE="$(mm_entry "$QWEN_ID" "$WORK/fake/model-00001-of-00002.gguf" '["text"]')"
Q_SPLIT="$(mm_entry "$QWEN_ID" "$WORK/split/model-00001-of-00002.gguf" '["text"]')"
Q_SPLIT_TAIL="$(mm_entry "$QWEN_ID" "$WORK/split-tail/model-00001-of-00002.gguf" '["text"]')"
B="$(mm_entry "$BONSAI_ID" "$WORK/plain/model-00001-of-00002.gguf" '["text"]')"
B_LOADED="$(mm_entry "$BONSAI_ID" "$WORK/plain/model-00001-of-00002.gguf" '["text"]' loaded)"
NOARGS_LISTING='{"data":[{"id":"qwen4-35b-a3b-uncensored","architecture":{"input_modalities":["text"]}},{"id":"bonsai-2.5-27b-q2_0"}]}'
# The spaced form of the second serializer: every comma and colon padded.
Q_TEXT_SPACED="$(printf '%s' "$Q_TEXT" | sed 's/[:,]/& /g')"
PRESET_MM="$PRESET_OK"
ES_MM="$(es_of "$PRESET_MM")"

run_case "projector-mounted" pass '1 listed with images, none text-only beside a projector' "$(mm_listing "$Q" "$B")" "$ES_MM" 1 8850
run_case "projector-blind" fail 'listed text-only beside a projector: qwen4-35b-a3b-uncensored ' "$(mm_listing "$Q_TEXT" "$B")" "$ES_MM" 1 8850
run_case "projector-blind-spaced-json" fail 'listed text-only beside a projector: qwen4-35b-a3b-uncensored ' "$(mm_listing "$Q_TEXT_SPACED" "$B")" "$ES_MM" 1 8850
run_case "projector-blind-before-a-loaded-model" fail 'listed text-only beside a projector: qwen4-35b-a3b-uncensored ' "$(mm_listing "$Q_TEXT" "$B_LOADED")" "$ES_MM" 1 8850
run_case "projector-file-that-is-no-gguf" pass '0 listed with images, none text-only beside a projector' "$(mm_listing "$Q_FAKE" "$B")" "$ES_MM" 1 8850
run_case "projector-split-first-shard-counts" fail 'listed text-only beside a projector: qwen4-35b-a3b-uncensored ' "$(mm_listing "$Q_SPLIT" "$B")" "$ES_MM" 1 8850
run_case "projector-a-second-shard-alone-is-none" pass '0 listed with images, none text-only beside a projector' "$(mm_listing "$Q_SPLIT_TAIL" "$B")" "$ES_MM" 1 8850
run_case "listing-without-arguments" pass '0 listed with images, none text-only beside a projector' "$NOARGS_LISTING" "$ES_MM" 1 8850

# No jq: nothing was judged, and the verdict says so instead of passing.
mkdir -p "$WORK/nojq"
for tool in bash sed grep head tr dirname find sort; do
  ln -s "$(command -v "$tool")" "$WORK/nojq/$tool"
done
run_case "no-jq-on-path" warn 'NO jq on PATH, so the projector of no model was checked' "$(mm_listing "$Q_TEXT" "$B")" "$ES_MM" 1 8850 "" "$WORK/nojq"

# The preset path while the unit is not running: /run/llama-chat is gone,
# the template its ExecStartPre copies stands in.
PRE_START="$WORK/pre-start.sh"
printf '#! /bin/bash\nset -euo pipefail\nwork=/run/llama-chat/models.ini\ncp -- %s "$work"\nexit 0\n' "$PRESET_OK" >"$PRE_START"
ES_MM_GONE="$(es_of "$WORK/run/models.ini")"
ES_PRE_GONE="{ path=$PRE_START ; argv[]=$PRE_START /run/llama-chat/models.ini ; ignore_errors=no ; }"
run_case "runtime-preset-gone-template-read" pass 'lists all 2 preset model' "$LISTING_OK" "$ES_MM_GONE" 1 8850 "$ES_PRE_GONE"
run_case "runtime-preset-gone-no-template" skip 'not in router mode' "$LISTING_OK" "$ES_MM_GONE" 1 8850

# ---- thinking levels (2026-12-13) ------------------------------------------
# Stand-ins: a GGUF is the magic, binary filler, then the template text; the
# prefix bounds are per case so the widening logic is exercised on bytes, not
# on the real 28 GB file.
TPL_QWEN="$WORK/tpl-qwen.jinja"
cat >"$TPL_QWEN" <<'JINJA'
{%- set reasoning_effort = reasoning_effort | default(none) -%}
{%- if reasoning_effort is not none and reasoning_effort not in ('xhigh', 'high', 'low', 'off') -%}
    {{- raise_exception('Unexpected reasoning effort ' ~ reasoning_effort ~ '. Supported efforts are xhigh, high, low and off.') -}}
{%- endif -%}
{%- if enable_thinking -%}
    {%- if reasoning_effort == 'off' -%}
        {{- raise_exception('Conflicting thinking settings: enable_thinking=true with reasoning_effort=off.') -}}
    {%- endif -%}
{%- else -%}
    {%- if reasoning_effort is not none and reasoning_effort != 'off' -%}
        {{- raise_exception('Conflicting thinking settings: enable_thinking=false with reasoning_effort=' ~ reasoning_effort ~ '.') -}}
    {%- endif -%}
{%- endif -%}
JINJA
printf '{%%- if reasoning_effort == "low" -%%}short{%%- elif reasoning_effort == "medium" -%%}mid{%%- elif reasoning_effort == "high" -%%}long{%%- endif -%%}\n' >"$WORK/tpl-compare.jinja"
printf '{%%- if enable_thinking -%%}<think>{%%- endif -%%}\n' >"$WORK/tpl-none.jinja"
printf "{%%- if reasoning_effort == 'off' -%%}{{ raise_exception('off') }}{%%- endif -%%}\n" >"$WORK/tpl-off.jinja"

mk_gguf() { # <file> <filler-bytes> <template-file>
  {
    printf 'GGUF'
    head -c "$2" /dev/zero | tr '\0' '\001'
    cat "$3"
  } >"$1"
}
mk_gguf "$WORK/brain-qwen.gguf" 64 "$TPL_QWEN"
mk_gguf "$WORK/brain-compare.gguf" 64 "$WORK/tpl-compare.jinja"
mk_gguf "$WORK/brain-none.gguf" 64 "$WORK/tpl-none.jinja"
mk_gguf "$WORK/brain-off.gguf" 64 "$WORK/tpl-off.jinja"
mk_gguf "$WORK/brain-wide.gguf" 6000 "$TPL_QWEN"
mk_gguf "$WORK/brain-beyond.gguf" 9000 "$TPL_QWEN"

PRESET_T="$WORK/preset-thinking.ini"
cat >"$PRESET_T" <<INI
version = 1

[*]
load-on-startup = false

[qwen4-35b-a3b-uncensored]
c = 204800
model = $WORK/brain-qwen.gguf

[cmp]
model = $WORK/brain-compare.gguf

[none]
model = $WORK/brain-none.gguf

[off]
model = $WORK/brain-off.gguf

[tplfile]
chat-template-file = $TPL_QWEN
model = $WORK/brain-none.gguf

[wide]
model = $WORK/brain-wide.gguf

[beyond]
model = $WORK/brain-beyond.gguf

# The decoy matches the dotted alias as a REGEX (a dot is "any character"):
# a section lookup that does not escape reads this one and finds no levels.
[cmpXdotted-2.5]
model = $WORK/brain-none.gguf

[cmp.dotted-2.5]
model = $WORK/brain-compare.gguf

[no-model]
c = 4096

[missing]
model = $WORK/does-not-exist.gguf
INI

mk_rc() { # <file> <lines...>
  local f=$1
  shift
  printf '%s\n' "$@" >"$f"
}
PLAIN='  model add llama-chat/qwen4-35b-a3b-uncensored --name "Local (plain)" --context-window 204800'
OTHER='  model add openai/gpt-x --thinking always --reasoning-level low'
mk_rc "$WORK/rc-ok" \
  '# a comment that mentions model add llama-chat-thinking/qwen4 --reasoning-level low' \
  "$PLAIN" \
  '  model add llama-chat-thinking/qwen4-35b-a3b-uncensored --name "Local (qwen4, thinking)" --thinking always --reasoning-effort high --reasoning-level low --reasoning-level high --reasoning-level xhigh'
mk_rc "$WORK/rc-bad-level" '  model add lens/qwen4-35b-a3b-uncensored --thinking always --reasoning-effort high --reasoning-level low --reasoning-level medium --reasoning-level high'
mk_rc "$WORK/rc-bad-default" '  model add lens/qwen4-35b-a3b-uncensored --thinking always --reasoning-effort medium --reasoning-level low --reasoning-level high'
mk_rc "$WORK/rc-extra" '  model add lens/qwen4-35b-a3b-uncensored --thinking always --reasoning-effort low --reasoning-level low'
mk_rc "$WORK/rc-no-record" "$PLAIN" "$OTHER"
mk_rc "$WORK/rc-none" '  model add lens/none --thinking always --reasoning-level low'
mk_rc "$WORK/rc-off" '  model add lens/off --thinking always --reasoning-level low'
mk_rc "$WORK/rc-compare" '  model add lens/cmp --thinking always --reasoning-effort high --reasoning-level low --reasoning-level medium --reasoning-level high'
mk_rc "$WORK/rc-dotted" '  model add lens/cmp.dotted-2.5 --thinking always --reasoning-effort high --reasoning-level low --reasoning-level high'
mk_rc "$WORK/rc-tplfile" '  model add lens/tplfile --thinking always --reasoning-effort low --reasoning-level low --reasoning-level xhigh'
mk_rc "$WORK/rc-no-model" '  model add lens/no-model --thinking always --reasoning-level low'
mk_rc "$WORK/rc-wide" '  model add lens/wide --thinking always --reasoning-effort high --reasoning-level low'
mk_rc "$WORK/rc-beyond" '  model add lens/beyond --thinking always --reasoning-level low'
mk_rc "$WORK/rc-missing" '  model add lens/missing --thinking always --reasoning-level low'

# run_case_think <name> <expected: pass|fail|skip> <marker> <rc-file> <head-bytes> <max-bytes> [warn-marker] [forbid-warn: 1]
# Exactly one verdict of the expected kind and none of another kind; a WARN
# line is checked separately when a case names one or forbids it.
run_case_think() {
  local name="$1" expect="$2" marker="$3" rcfile="$4" head_bytes="$5" max_bytes="$6" warn_marker="${7:-}" forbid_warn="${8:-0}"
  local EXECSTART="$ES_ROUTER_T" unit_present=1
  [ "$name" != think-not-router-mode ] || EXECSTART="$ES_SINGLE"
  [ "$name" != think-unit-absent ] || unit_present=0
  local out got others warns
  out="$(
    bash -c '
      # errexit too: the battery runs under it, and a verdict that aborts the
      # script instead of printing is the bug the "without levels" leg pins.
      set -euo pipefail
      LIB="$1" CRUSH_RC="$2" HEAD="$3" MAX="$4" EXECSTART="$5" UNIT_PRESENT="$6"
      export LLAMA_CHAT_TEMPLATE_HEAD_BYTES="$HEAD" LLAMA_CHAT_TEMPLATE_MAX_BYTES="$MAX"
      report_pass() { printf "VERDICT=pass %s\n" "$*"; }
      report_fail() { printf "VERDICT=fail %s\n" "$*"; }
      report_skip() { printf "VERDICT=skip %s\n" "$*"; }
      report_warn() { printf "VERDICT=warn %s\n" "$*"; }
      systemctl() {
        case "$*" in
          *"list-unit-files"*)
            [ "$UNIT_PRESENT" = 1 ] || return 1
            printf "%s\n" "llama-chat.service enabled enabled"
            return 0
            ;;
          *"show llama-chat -p ExecStart"*) printf "%s" "$EXECSTART"; return 0 ;;
        esac
        return 0
      }
      # shellcheck disable=SC1090
      source "$LIB"
      check_llama_chat_thinking_levels
    ' _ "$LIB" "$rcfile" "$head_bytes" "$max_bytes" "$EXECSTART" "$unit_present" 2>&1
  )" || flat="(the harness exited before printing a verdict)"
  [ -n "${flat:-}" ] || flat="$(printf '%s' "$out" | tr '\n' ' ')"
  got="$(printf '%s\n' "$out" | sed -n 's/^VERDICT=\([a-z]*\).*/\1/p' | grep -v '^warn$' | head -1)"
  others="$(printf '%s\n' "$out" | sed -n 's/^VERDICT=\([a-z]*\).*/\1/p' | grep -v -x -e "$expect" -e warn | grep -c . || true)"
  if [ "$got" != "$expect" ] || [ "$others" != 0 ]; then
    bad "$name: expected one VERDICT=$expect and no other, got '${got:-<none>}' (+$others other) — output: $flat"
    return
  fi
  if [ -n "$marker" ] && ! printf '%s' "$out" | grep -qE "$marker"; then
    bad "$name: verdict $expect but message '$marker' absent — output: $flat"
    return
  fi
  warns="$(printf '%s\n' "$out" | sed -n 's/^VERDICT=warn //p')"
  if [ "$forbid_warn" = 1 ] && [ -n "$warns" ]; then
    bad "$name: unexpected WARN — $warns"
    return
  fi
  if [ -n "$warn_marker" ] && ! printf '%s' "$warns" | grep -qE "$warn_marker"; then
    bad "$name: WARN '$warn_marker' absent — output: $flat"
    return
  fi
  ok "$name: $expect${marker:+ ($marker)}${warn_marker:+ + warn ($warn_marker)}"
}

ES_ROUTER_T="{ path=/nix/store/x-llama-server ; argv[]=/nix/store/x-llama-server --models-preset $PRESET_T --models-max 1 ; }"
BIG=536870912
run_case_think "think-record-matches-template" pass 'qwen4-35b-a3b-uncensored: levels low,high,xhigh and default high are accepted' "$WORK/rc-ok" 4096 "$BIG" "" 1
run_case_think "think-level-rejected" fail 'rejects effort level\(s\): medium \(a thinking request' "$WORK/rc-bad-level" 4096 "$BIG"
run_case_think "think-default-rejected" fail 'rejects effort level\(s\): medium \(the default effort\)' "$WORK/rc-bad-default" 4096 "$BIG"
run_case_think "think-template-offers-more" pass 'levels low and default low are accepted' "$WORK/rc-extra" 4096 "$BIG" 'also accepts effort level\(s\): high xhigh'
run_case_think "think-no-record" skip 'no crush model record declares reasoning levels' "$WORK/rc-no-record" 4096 "$BIG"
run_case_think "think-template-without-levels" fail 'none: no effort levels readable' "$WORK/rc-none" 4096 "$BIG"
run_case_think "think-template-knows-only-off" fail 'off: no effort levels readable' "$WORK/rc-off" 4096 "$BIG"
run_case_think "think-comparison-style-template" pass 'cmp: levels low,medium,high and default high are accepted' "$WORK/rc-compare" 4096 "$BIG"
run_case_think "think-dotted-alias" pass 'cmp\.dotted-2\.5: levels low,high and default high are accepted' "$WORK/rc-dotted" 4096 "$BIG"
run_case_think "think-chat-template-file" pass 'tplfile: levels low,xhigh and default low are accepted' "$WORK/rc-tplfile" 4096 "$BIG"
run_case_think "think-section-without-model" fail 'no-model: the preset section names neither a model nor a chat-template-file' "$WORK/rc-no-model" 4096 "$BIG"
run_case_think "think-declaration-beyond-first-prefix" pass 'wide: levels low and default high are accepted' "$WORK/rc-wide" 4096 65536
run_case_think "think-declaration-beyond-maximum" fail 'beyond: no effort levels readable' "$WORK/rc-beyond" 4096 8192
run_case_think "think-model-file-missing" fail 'missing: template source unreadable' "$WORK/rc-missing" 4096 "$BIG"
run_case_think "think-no-crushrc" skip 'no crushrc to read' "" 4096 "$BIG"
run_case_think "think-crushrc-unreadable" skip 'no crushrc to read' "$WORK/no-such-crushrc" 4096 "$BIG"
run_case_think "think-not-router-mode" skip 'not in router mode' "$WORK/rc-ok" 4096 "$BIG"
run_case_think "think-unit-absent" skip 'unit absent from systemd' "$WORK/rc-ok" 4096 "$BIG"

printf '\n=== llama-chat-catalogue-selftest: %d passed, %d failed ===\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
