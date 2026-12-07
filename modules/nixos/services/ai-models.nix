# Centralized AI model storage with unified directory structure
_: {
  flake.nixosModules.ai-models =
    {
      config,
      lib,
      ...
    }:
    let
      cfg = config.services.ai-models;
      inherit (config.users) primaryUser;
      inherit (import ../../../lib/default.nix lib) mkStateDir;
    in
    {
      options.services.ai-models = {
        enable = lib.mkEnableOption "Centralized AI model storage — unified directory structure, env vars, and permissions";

        baseDir = lib.mkOption {
          type = lib.types.str;
          default = "/data/ai";
          description = "Base directory for all AI model and tool data";
        };

        user = lib.mkOption {
          type = lib.types.str;
          default = primaryUser;
          description = "User owning AI model files";
        };

        group = lib.mkOption {
          type = lib.types.str;
          default = "users";
          description = "Group owning AI model files";
        };

        paths = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          readOnly = true;
          description = ''
            Derived paths for all AI directories, computed from baseDir.
            Read-only by construction: a service that wants a different
            tree sets baseDir, so no consumer can be pointed somewhere
            the tmpfiles rules below do not create.
          '';
          default = {
            # ollama paths REMOVED 2026-10-12 with the service (owner
            # directive: bad abstraction on top of llama.cpp);
            # /data/ai/models/ollama on disk is owner-reclaim residue.
            gguf = "${cfg.baseDir}/models/gguf";
            whisper = "${cfg.baseDir}/models/whisper";
            jan = "${cfg.baseDir}/models/jan";
            vision = "${cfg.baseDir}/models/vision";
            image = "${cfg.baseDir}/models/image";
            embeddings = "${cfg.baseDir}/models/embeddings";
            tts = "${cfg.baseDir}/models/tts";
            huggingface = "${cfg.baseDir}/cache/huggingface";
            huggingface-hub = "${cfg.baseDir}/cache/huggingface/hub";
            huggingface-transformers = "${cfg.baseDir}/cache/huggingface/transformers";
            # FastFlowLM model storage — mmap'd at runtime by the NPU runtime.
            fastflowlm = "${cfg.baseDir}/models/fastflowlm";
            # Scratch space for notebooks/agent workspaces (jupyter, gpu-python).
            workspaces = "${cfg.baseDir}/workspaces";
          };
        };
      };

      config = lib.mkIf cfg.enable {
        # Every directory the module creates is either a parent of the tree or
        # one of paths' own values, so a new entry cannot exist in `paths`
        # without a tmpfiles rule.
        systemd.tmpfiles.rules = map (path: mkStateDir path "0755" cfg.user cfg.group) (
          [
            cfg.baseDir
            "${cfg.baseDir}/models"
            "${cfg.baseDir}/cache"
          ]
          ++ lib.attrValues cfg.paths
        );

        environment.sessionVariables = {
          HF_HOME = cfg.paths.huggingface;
          HF_HUB_CACHE = cfg.paths.huggingface-hub;
          HUGGINGFACE_HUB_CACHE = cfg.paths.huggingface-hub;
          TRANSFORMERS_CACHE = cfg.paths.huggingface-transformers;
          LLAMA_MODEL_PATH = cfg.paths.gguf;
        };
      };
    };
}
