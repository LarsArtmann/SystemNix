# The crush rc lines for the local chat brain (services.llama-chat): the
# plain lens and the thinking lens. Read by platforms/nixos/users/home.nix
# and pinned by tests/test-llama-chat-accelerator.nix.
#
# Thinking is a second MODEL ENTRY here, not a session flag. A crush model
# over a custom openai-compatible provider (type llamacpp) is wired for
# thinking by its model record alone: crush v1.0.0 puts `reasoning_effort` on
# the wire only for a record that declares reasoning levels and sends nothing
# for one that does not, and that code path never reads --think (wire-captured
# 2026-12-13: --think and --reasoning-effort on the level-less record changed
# nothing). So the thinking lens is the same served model id under a second
# provider id: both lenses hit the same loaded child, nothing is loaded twice.
#
# Why the lens carries BOTH fields: llama.cpp 1.1.1 merges a request's
# chat_template_kwargs over the server's default, which is
# enable_thinking=false (thinkingDefault), and Qwen4's template treats
# enable_thinking=false together with a real reasoning_effort as a conflict
# (HTTP 500). The extra body's enable_thinking=true lifts the default and the
# reasoning_effort selects the level. Proven on the deployed unit 2026-12-13
# through POST /apply-template (the chat endpoint's own request parser, no
# generation): a plain request is off, either field alone is off or 500, both
# render the level. Table: docs/services/llama-chat.md "Thinking".
lib: llamaChat:
let
  inherit (llamaChat)
    port
    alias
    ctxSize
    reasoningEffort
    reasoningEfforts
    ;
  maxTokens = 8192;
in
{
  plain = ''
    provider add llama-chat --type llamacpp --base-url "http://127.0.0.1:${toString port}/v1" --discover-models false
    model add llama-chat/${alias} --name "Local llama.cpp (${alias})" --context-window ${toString ctxSize} --default-max-tokens ${toString maxTokens}
  '';

  thinking = ''
    provider add llama-chat-thinking --type llamacpp --base-url "http://127.0.0.1:${toString port}/v1" --discover-models false --extra-body '{"chat_template_kwargs":{"enable_thinking":true}}'
    model add llama-chat-thinking/${alias} --name "Local llama.cpp (${alias}, thinking)" --context-window ${toString ctxSize} --default-max-tokens ${toString maxTokens} --thinking always --reasoning-effort ${reasoningEffort} ${
      lib.concatMapStringsSep " " (level: "--reasoning-level ${level}") reasoningEfforts
    }
  '';

  # The metered repoint (later statements win: only the base URL and the auth
  # path change). One meter upstream serves both lenses. `indent` goes before
  # every line after the first: when a multi-line string is interpolated into
  # an indented rc block, the line that carries the interpolation already sits
  # at the caller's column and the later lines keep whatever the string carries.
  metered =
    indent: aiMeterPort:
    let
      line =
        provider:
        ''provider add ${provider} --base-url "http://127.0.0.1:${toString aiMeterPort}/v1/llama-chat" --api-key "$(cat /run/ai-meter-keys/crush)"'';
    in
    (line "llama-chat") + "\n" + indent + (line "llama-chat-thinking") + "\n";
}
