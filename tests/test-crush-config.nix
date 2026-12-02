# Wiring test for the crush-config HM module (github:LarsArtmann/crush-config)
# — phase 2 (2026-09-15): the module renders the crushrc AND installs the
# global agent context (AGENTS.md + references/) from the repo.
#
# Pure eval against the LOCKED input rev — the same module source production
# consumes, so a repo-side regression cannot pass here after a lock bump.
# A consumer host that silently loses the agent-context install loads every
# crush session without the global guidelines (the phase-2 failure mode).
#
# Negative case note: pass/fail is decided at EVAL time, so a passing
# derivation always has the same store path (eval-cache trap). The mutation
# case below (agent-context entry removed must be CAUGHT) is what proves the
# checker bites; it was additionally hand-probed via extendModules before
# being trusted.
{
  pkgs,
  inputs,
}:
let
  inherit (pkgs) lib;
  inherit (inputs.crush-config.homeManagerModules) crush;

  # Stub module system: the HM module only writes xdg.configFile entries.
  eval =
    extra:
    (lib.evalModules {
      modules = [
        {
          options.xdg.configFile = lib.mkOption {
            type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
          };
        }
        crush
        {
          programs.crush-config = {
            enable = true;
            # evo-x2 shape (platforms/nixos/users/home.nix): the host-coupled
            # wrapper (as the user config writes it; the qmd MCP was
            # rescoped to ~/projects/CV/.crushrc on 2026-10-09, so no mcps
            # ride the global crushrc anymore).
            golangciLintLspCommand = "$HOME/.local/bin/golangci-lint-lsp-wrapper";
          };
        }
        extra
      ];
    }).config;

  cfg = eval { };
  files = cfg.xdg.configFile;
  rc = files."crush/crushrc".text;

  # Agent context = the installed files minus the module's own RENDERED
  # configuration. crush.json joined crushrc at the 2026-12-02 upstream tip
  # (5f1129013) and turned this case red on a wiring that was intact: the
  # filter had assumed crushrc was the only rendered file.
  renderedConfigFiles = [
    "crush/crushrc"
    "crush/crush.json"
  ];
  agentDocFiles = lib.filterAttrs (
    n: _: lib.hasPrefix "crush/" n && !(builtins.elem n renderedConfigFiles)
  ) files;

  # "Installed from the repo": every agent-context entry's source lies in the
  # locked input, so a copy or a stub cannot satisfy the case.
  fromRepo = n: lib.hasPrefix inputs.crush-config.outPath (toString files.${n}.source);

  # The exact phase-2 regression: the agent-context install vanishes (e.g.
  # someone reverts the module to crushrc-only). The checker must notice.
  strippedDocFiles = builtins.removeAttrs agentDocFiles [ "crush/AGENTS.md" ];
  strippedLooksWired = strippedDocFiles ? "crush/AGENTS.md";

  doubleBlank = m: lib.hasInfix "\n\n\n" m;

  cases = [
    {
      # Asserts the contract the case is named for, nothing about what else
      # the module may render beside it (the 2026-11-25 lesson on this file:
      # a text or shape assumption about the upstream module turns red at the
      # next lock bump without any consumer regression).
      name = "agent-context-installed-from-repo";
      pass =
        agentDocFiles ? "crush/AGENTS.md"
        && builtins.length (builtins.attrNames agentDocFiles) > 2
        && lib.all fromRepo (builtins.attrNames agentDocFiles);
    }
    {
      name = "installed-agents-md-is-the-real-guidelines";
      pass =
        files ? "crush/AGENTS.md"
        && lib.hasInfix "# Parakletos" (builtins.readFile files."crush/AGENTS.md".source);
    }
    {
      name = "host-coupled-values-rendered-quoted";
      pass =
        lib.hasInfix "lsp add golangci_lint_ls --command \"$HOME/.local/bin/golangci-lint-lsp-wrapper\"" rc
        && !lib.hasInfix "mcp add qmd" rc;
    }
    {
      # Model DECLARATIONS are not text-asserted here (2026-11-25): crush-config
      # owns them (its `module-render-defaults` check pins the model block), and
      # a text conjunct on `model add zai/glm-5.3-flash` would have turned red
      # at the lock bump that dropped that hand declaration. This consumer
      # asserts the model as deployed BEHAVIOR instead:
      # scripts/post-deploy-check.sh -> crush-rc-test.sh --expect-live (a catalog
      # provider's models list even when it is disabled; --expect-model proved
      # nothing, found 2026-11-27) plus the crush-config live and wire harnesses.
      name = "personal-set-rendered";
      pass =
        lib.hasInfix "crush_key synthetic synthetic_api_key" rc
        && lib.hasInfix "option context-path $HOME/.config/crush/AGENTS.md" rc;
    }
    {
      name = "rc-blank-line-discipline";
      pass = !doubleBlank rc;
    }
    {
      name = "comment-sits-directly-above-its-statement";
      pass = !lib.hasInfix "disabled.\n\nprovider add minimax" rc;
    }
    {
      name = "removed-agent-context-caught";
      pass = !strippedLooksWired;
    }
  ];

  broken = map (c: c.name) (builtins.filter (c: !c.pass) cases);
in
if broken == [ ] then
  pkgs.runCommand "test-crush-config" { } "touch $out"
else
  throw ''
    crush-config wiring regression: ${lib.concatStringsSep ", " broken}

    The locked github:LarsArtmann/crush-config rev no longer satisfies the
    phase-2 contract (crushrc render + AGENTS.md/references install). Either
    the lock needs bumping to a rev carrying the phase-2 module, or the
    module broke — check
    ${inputs.crush-config.outPath}/modules/home-manager/crush.nix
  ''
