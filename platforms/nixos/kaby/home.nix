# The Home Manager home of kaby's primary user: the crush parity set.
#
# Only what `kaby.crush.enable` needs (owner ruling 2026-12-11). evo-x2's home
# (platforms/nixos/users/home.nix and common/home-base.nix) is NOT imported:
# it carries the desktop stack, Go, the browser and about thirty program
# configs this server has no use for. What is shared is shared on purpose:
# the fleet's SSH client config and the crush-config renderer.
#
# The arguments `nix-ssh-config` and `crush-config` come from the host
# assembly's `home-manager.extraSpecialArgs` (systems/kaby-modules.nix).
{
  nix-ssh-config,
  crush-config,
  ...
}:
{
  imports = [
    nix-ssh-config.homeManagerModules.ssh
    ../../common/programs/ssh-config.nix
    crush-config.homeManagerModules.crush
  ];

  home = {
    enableNixpkgsReleaseCheck = false;
    stateVersion = "25.11";
  };

  # The rc, the model declarations and the agent context come from the
  # crush-config repo (github:LarsArtmann/crush-config). No host-coupled
  # value lives here: kaby has no ai-meter, and the llama.cpp base URL is
  # set by the platform module when its AI server is on.
  programs.crush-config = {
    enable = true;
    # Off since 2026-12-08 (owner decision, the same on evo-x2): the reminder
    # is re-sent with every later tool result of a session.
    sessionReminders = false;
  };
}
