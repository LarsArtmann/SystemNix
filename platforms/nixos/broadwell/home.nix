# The Home Manager home of broadwell's primary user: the crush parity set.
#
# Only what `broadwell.crush.enable` needs (owner ruling 2026-12-11). evo-x2's
# home (platforms/nixos/users/home.nix and common/home-base.nix) is NOT
# imported: it carries the desktop stack, Go, the browser and about thirty
# program configs this box has no use for. What is shared is shared on
# purpose: the fleet's SSH client config and the crush-config renderer.
#
# The arguments `nix-ssh-config` and `crush-config` come from the host
# assembly's `home-manager.extraSpecialArgs` (systems/broadwell-modules.nix).
{
  lib,
  nix-ssh-config,
  crush-config,
  osConfig,
  ...
}:
let
  # The AI route of this box, read from the platform module: no host-coupled
  # value lives in this file.
  crush = osConfig.broadwell.crush or null;
  route =
    lib.optionalString (crush != null) ''
      # evo-x2's ai-meter over the LAN door (platforms/common/ai-meter-api.nix).
      # This box holds no provider key: the renderer's `crush_key` lines above
      # found none and disabled those providers, and the two lines below are
      # what turns zai and gemini back on, metered. Later statements win.
      #
      # Reachability gate, the evo-x2 pattern (platforms/nixos/users/home.nix):
      # while the door is closed the providers stay disabled instead of every
      # call failing, and crush shows none of them rather than a broken one.
      # The BODY is the gate, not the status: Caddy answers a name it has no
      # vHost for with its own catch-all, and a proxy that is up answers
      # exactly this. `if` only: a failing statement aborts the WHOLE config
      # load, a failing condition inside `if` does not.
      if [ -f ${crush.clientKeyPath} ] && [ "$(curl -fsS --max-time 3 "${crush.aiMeterUrl}${healthPath}" 2>/dev/null)" = '{"status":"ok"}' ]; then
        provider add zai --base-url "${crush.aiMeterUrl}${zaiPath}" --api-key "$(cat ${crush.clientKeyPath})" --disable false
        provider add gemini --base-url "${crush.aiMeterUrl}${geminiPath}" --api-key "$(cat ${crush.clientKeyPath})" --disable false
        # Small slot (summarization/compaction), the same pin as evo-x2.
        model small zai/glm-4.7-flash
      fi
    '';
  healthPath = (import ../../../common/ai-meter-api.nix).healthPath;
  upstreamPath = (import ../../../common/ai-meter-api.nix).upstreamPath;
  zaiPath = upstreamPath "zai";
  geminiPath = upstreamPath "gemini";
in
{
  imports = [
    nix-ssh-config.homeManagerModules.ssh
    ../../common/programs/ssh-config.nix
    crush-config.homeManagerModules.crush
  ];

  home = {
    enableNixpkgsReleaseCheck = false;
    stateVersion = "27.05";
  };

  # The rc, the model declarations and the agent context come from the
  # crush-config repo (github:LarsArtmann/crush-config). The one thing this
  # box adds is its AI route (`route` above); it has no AI server of its own.
  programs.crush-config = {
    enable = true;
    # Off since 2026-12-08 (owner decision, the same on evo-x2): the reminder
    # is re-sent with every later tool result of a session.
    sessionReminders = false;
    extraRc = route;
  };
}
