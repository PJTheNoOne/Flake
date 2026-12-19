# Neovim, built with nixCats. The Lua config lives in ./nvim/init.lua
{ inputs, ... }:
{
  home-manager.users.pj = {
    imports = [
      inputs.nixCats.homeModule
    ];

    nixCats = {
      enable = true;

      luaPath = "${./nvim}";
      packageNames = [ "nixCats" ];

      # Use categoryDefinitions.merge (it IS a function here)
      categoryDefinitions.merge = { pkgs, settings, categories, name, ... }: {
        # Standard category names from nixCats
        startupPlugins = {
          general = with pkgs.vimPlugins; [
            nvim-treesitter.withAllGrammars
            telescope-nvim
            plenary-nvim
          ];
        };

        # For LSPs and tools, use either:
        # 1. propagatedBuildInputs (they get added to PATH)
        propagatedBuildInputs = {
          general = with pkgs; [
            lua-language-server
            nixd
          ];
        };

        # Or 2. environmentVariables to set PATH directly
        # environmentVariables = {
        #   general = {
        #     PATH = with pkgs; lib.makeBinPath [ lua-language-server nixd ];
        #   };
        # };
      };

      packageDefinitions.merge = {
        nixCats = { pkgs, ... }: {
          settings = {
            wrapRc = true;
            aliases = [ "vim" "vi" ];
            # Neovim 0.13 renamed share/applications/nvim.desktop to
            # org.neovim.nvim.desktop, but nixCats' wrapper still expects the
            # old name. Add a symlink until nixCats is fixed upstream.
            neovim-unwrapped = pkgs.neovim-unwrapped.overrideAttrs (prev: {
              postInstall = (prev.postInstall or "") + ''
                if [ ! -e $out/share/applications/nvim.desktop ]; then
                  ln -s org.neovim.nvim.desktop $out/share/applications/nvim.desktop
                fi
              '';
            });
          };
          categories = {
            general = true;
          };
        };
      };
    };
  };
}
