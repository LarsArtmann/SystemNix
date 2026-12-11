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
#   4 a model LOADED at rest                 → FAIL (load-on-startup=false)
#   5 endpoint dead                          → FAIL (unreachable)
#   6 unit not in router mode                → SKIP (no --models-preset)
#   7 unit absent from systemd               → SKIP
#   8 port unresolvable (no manifest)        → SKIP
#   9 preset with no model sections          → FAIL (empty generated INI)
#
# Leg 3 is the one that matters most: the assertion exists because a model id
# that never reaches /v1/models is invisible to every other check — the unit is
# healthy, /health answers, and only the consumer that names that model fails.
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
c = 131072
model = /data/models/llm/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M-00001-of-00002.gguf
INI

PRESET_EMPTY="$WORK/preset-empty.ini"
printf 'version = 1\n\n[*]\nload-on-startup = false\n' >"$PRESET_EMPTY"

LISTING_OK='{"object":"list","data":[{"id":"qwen4-35b-a3b-uncensored","status":{"value":"unloaded"}},{"id":"bonsai-2.5-27b-q2_0","status":{"value":"unloaded"}}]}'
LISTING_SPACED='{"data":[ { "id" : "qwen4-35b-a3b-uncensored", "status": { "value" : "unloaded" } }, { "id" : "bonsai-2.5-27b-q2_0" } ]}'
LISTING_MISSING='{"data":[{"id":"qwen4-35b-a3b-uncensored","status":{"value":"unloaded"}}]}'
LISTING_LOADED='{"data":[{"id":"qwen4-35b-a3b-uncensored","status":{"value":"loaded"}},{"id":"bonsai-2.5-27b-q2_0","status":{"value":"unloaded"}}]}'

# run_case <name> <expected: pass|fail|skip> <marker> <listing> <execstart> <unit-present: 0|1> <port>
run_case() {
  local name="$1" expect="$2" marker="$3" listing="$4" execstart="$5" units="$6" port="$7"
  local out
  out="$(
    bash -c '
      set -uo pipefail
      LIB="$1" LISTING="$2" EXECSTART="$3" UNITS="$4" PORT_LLAMA_CHAT="$5" WORK="$6"
      report_pass() { printf "VERDICT=pass %s\n" "$*"; }
      report_fail() { printf "VERDICT=fail %s\n" "$*"; }
      report_skip() { printf "VERDICT=skip %s\n" "$*"; }
      report_warn() { printf "VERDICT=warn %s\n" "$*"; }
      systemctl() {
        case "$*" in
          *list-unit-files*) [ "$UNITS" = 1 ] && printf "llama-chat.service enabled\nllama-chat.socket enabled\n"; return 0 ;;
          *"show llama-chat -p ExecStart"*) printf "%s" "$EXECSTART"; return 0 ;;
        esac
        return 0
      }
      curl() { printf "%s" "$LISTING"; }
      # shellcheck disable=SC1090
      source "$LIB"
      check_llama_chat_catalogue
    ' _ "$LIB" "$listing" "$execstart" "$units" "$port" "$WORK" 2>&1
  )"
  local got
  got="$(printf '%s\n' "$out" | sed -n 's/^VERDICT=\([a-z]*\).*/\1/p' | head -1)"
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
run_case "loaded-at-rest" fail 'LOADED at rest' "$LISTING_LOADED" "$ES_ROUTER" 1 8850
run_case "endpoint-dead" fail 'unreachable on the manifest port' "" "$ES_ROUTER" 1 8850
run_case "not-router-mode" skip 'not in router mode' "$LISTING_OK" "$ES_SINGLE" 1 8850
run_case "unit-absent" skip 'unit absent from systemd' "$LISTING_OK" "$ES_SINGLE" 0 8850
run_case "port-unresolvable" skip 'port unresolvable' "$LISTING_OK" "$ES_ROUTER" 1 ""
run_case "empty-preset" fail 'has no model sections' "$LISTING_OK" "$ES_ROUTER_EMPTY" 1 8850

printf '\n=== llama-chat-catalogue-selftest: %d passed, %d failed ===\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
