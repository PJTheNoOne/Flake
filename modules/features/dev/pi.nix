# pi coding agent.
# Its editable config/state lives in ./pi/agent (git-ignored, outside the store).
{ ... }:
{
  home-manager.users.pj = { config, pkgs, lib, ... }: {
    programs.pi-coding-agent = {
      enable = true;
      extraPackages = [
        pkgs.nodejs
        pkgs.bun

      ];
      settings = {
        retry = {
          enabled = false;  # flip back to true once you're done debugging
          provider = {
            timeoutMs = 3600000;
          };
        };
        httpIdleTimeoutMs = 0;
      };
      configDir = "/home/pj/nix/modules/features/dev/pi/agent";

      # `pi install npm:...` / `pi install git:...` write the `packages` list into
      # settings.json. As a read-only store symlink that fails. Declared keys above
      # are re-applied on every switch; anything pi adds is kept.
      mutableSettings = true;

      # The local router needs no entry here: Pi's built-in llama.cpp support
      # defaults to http://127.0.0.1:8080. Run `/login llama.cpp` once, then
      # `/llama` to load a model and `/model` to pick it.
      #
      # The old craftingtable / commandblock / localhost providers pointed at
      # Ollama on :11434, which no longer exists, so they are gone. Reaching another
      # host's router from Pi is the pi-llama-cpp extension's job (see
      # modules/features/llm/README.md).
      #
      # shulker still runs Ollama and is not managed by this module, so Pi keeps
      # a hand-written entry for it.
    };

    # Make sure the mirrored directories exist so the links never dangle.
    home.activation.piDirs = lib.hm.dag.entryBefore [ "linkGeneration" ] ''
      for d in extensions skills prompts themes; do
        $DRY_RUN_CMD mkdir -p "${config.programs.pi-coding-agent.configDir}/$d"
      done
    '';

    # Editable bits of the pi config dir, mirrored into pi's DEFAULT location
    # (~/.pi/agent) as out-of-store symlinks. Anything that hardcodes the default
    # path (docs, skill installers, other agents, pi started without
    # PI_CODING_AGENT_DIR) ends up in the one real place, and edits are live
    # with no rebuild.
    home.file.".pi/agent/extensions".source    = config.lib.file.mkOutOfStoreSymlink "${config.programs.pi-coding-agent.configDir}/extensions";
    home.file.".pi/agent/skills".source        = config.lib.file.mkOutOfStoreSymlink "${config.programs.pi-coding-agent.configDir}/skills";
    home.file.".pi/agent/prompts".source       = config.lib.file.mkOutOfStoreSymlink "${config.programs.pi-coding-agent.configDir}/prompts";
    home.file.".pi/agent/themes".source        = config.lib.file.mkOutOfStoreSymlink "${config.programs.pi-coding-agent.configDir}/themes";
    home.file.".pi/agent/settings.json".source = config.lib.file.mkOutOfStoreSymlink "${config.programs.pi-coding-agent.configDir}/settings.json";
    home.file.".pi/agent/models.json".source   = config.lib.file.mkOutOfStoreSymlink "${config.programs.pi-coding-agent.configDir}/models.json";

    # docs + examples linked from the installed pi package. They follow the
    # package version, so a nixpkgs bump + rebuild updates them automatically.
    # Docs come from the built package (they survived the build)
    home.file."${config.programs.pi-coding-agent.configDir}/docs".source =
      "${config.programs.pi-coding-agent.package}/lib/node_modules/pi-monorepo/docs";

    # Examples were stripped from the build, so take them from the package's own source
    home.file."${config.programs.pi-coding-agent.configDir}/examples".source =
      "${config.programs.pi-coding-agent.package.src}/packages/coding-agent/examples";
  };
}
